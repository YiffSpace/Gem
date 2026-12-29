# frozen_string_literal: true

require("singleton")
require("concurrent/map")
require("active_support/core_ext/class/attribute")
require("active_support/core_ext/object/deep_dup")
require("active_support/core_ext/hash/indifferent_access")
require("active_support/core_ext/object/blank")

# This is intended to only be used externally, do not use it within this project.
# Either subclass it (`class Config < Builder`, prefix set with `self.env_name =`), or use
# `Builder["PREFIX"]` for a separate builder per env prefix.
module YiffSpace
  module Config
    class Builder
      include(Singleton)

      STATE = %i[list env_set file_set unset required reviver_map subconfigs default_blocks].freeze

      class_attribute(:list, default: [], instance_writer: false)
      class_attribute(:env_set, default: ActiveSupport::HashWithIndifferentAccess.new, instance_writer: false)
      class_attribute(:file_set, default: ActiveSupport::HashWithIndifferentAccess.new, instance_writer: false)
      class_attribute(:unset, default: [], instance_writer: false)
      class_attribute(:required, default: [], instance_writer: false)
      class_attribute(:reviver_map, default: ActiveSupport::HashWithIndifferentAccess.new, instance_writer: false)
      class_attribute(:subconfigs, default: ActiveSupport::HashWithIndifferentAccess.new { |h, k| h[k] = {} }, instance_writer: false)
      class_attribute(:default_blocks, default: {}, instance_writer: false)
      class_attribute(:env_name, default: "CONFIG", instance_writer: false)
      class_attribute(:unused_env_handler, default: nil, instance_writer: false)

      BUILDERS = Concurrent::Map.new

      # Each subclass gets its own copy, so builders don't share options
      def self.inherited(subclass)
        super
        STATE.each { |key| subclass.public_send("#{key}=", public_send(key).deep_dup) }
      end

      # One builder per prefix, always the same instance
      def self.[](prefix)
        prefix = prefix.to_s
        BUILDERS.compute_if_absent(prefix) do
          Class.new(Builder) { self.env_name = prefix }.instance.extend(InstanceDSL)
        end
      end

      # Lets `Builder["PREFIX"].config(...)` work, since it hands out an instance rather than a class
      module InstanceDSL
        %i[config remove_config config_source reviver subconfig ensure_required_set! unused_env on_unused_env check_unused_env!].each do |method|
          define_method(method) { |*args, **kwargs, &block| self.class.public_send(method, *args, **kwargs, &block) }
        end
      end

      def self.config(name, type = :string, env: true, file: true, required: false, blank: false, &block)
        name = name.to_sym
        remove_config(name) if list.include?(name)
        list << name
        self.required << name if required
        if block
          default_blocks[name] = block
        else
          unset << name
          block = -> { raise(NotImplementedError, "Config option #{name} is not set") }
        end
        define_method(name) do |*args|
          env_or_value(name, args, blank: blank, &block)
        end
        if type == :boolean
          define_method("#{name}?") do |*args|
            public_send(name, *args)
          end
        end
        reviver(name, type) if type && type != :string
        env_set[name]  = env
        file_set[name] = env && file
      end

      def self.remove_config(name, reviver: false)
        name = name.to_sym
        list.delete(name)
        required.delete(name)
        unset.delete(name)
        default_blocks.delete(name)
        reviver_map.delete(name) if reviver
        env_set.delete(name)
        file_set.delete(name)
        remove_method(name) if method_defined?(name, false)
        remove_method("#{name}?") if method_defined?("#{name}?", false)
      end

      # Source of the block given to `config`, including its braces or do/end. nil if the option has no
      # block, or its source isn't available (e.g. `&:sym`, eval, irb). CRuby only.
      def self.config_source(name)
        block = default_blocks[name.to_sym]
        iseq  = block && RubyVM::InstructionSequence.of(block)
        path  = iseq&.absolute_path
        return nil unless path && File.file?(path)

        # Columns are byte offsets, and are what tells apart several blocks on one line
        first_line, first_column, last_line, last_column = iseq.to_a[4][:code_location]
        lines     = File.readlines(path, encoding: Encoding::UTF_8)[(first_line - 1)..(last_line - 1)]
        indent    = lines.first[/\A[ \t]*/]
        lines[-1] = lines.last.byteslice(0, last_column)
        lines[0]  = lines.first.byteslice(first_column..)
        lines.map { |line| line.delete_prefix(indent) }.join
      end

      def env_or_value(name, args, blank: false, &)
        value = env(name)
        value = nil if !value.nil? && value.blank? && !blank
        if value.nil?
          instance_exec(*args, &)
        else
          reviver = reviver_map.fetch(name, proc(&:itself))
          instance_exec(value, *args, &reviver)
        end
      end

      # <prefix>_<NAME> wins over <prefix>_<NAME>_FILE, which is read with its trailing newline removed
      def env(name)
        return nil unless env_set.fetch(name, true)

        key   = "#{self.class.env_name}_#{name.to_s.upcase}"
        value = ENV.fetch(key, nil)
        return value unless value.nil? && file_set.fetch(name, true)

        path = ENV.fetch("#{key}_FILE", nil)
        File.read(path).chomp if path.present?
      end

      def self.reviver(name, type = nil, &block)
        name = name.to_sym
        if block
          reviver_map[name] = block
          return
        end
        method            = case type
                            when :boolean
                              ->(v) { !v.match?(/\A(false|f|no|n|off|0)\z/i) }
                            when :integer, :number
                              ->(v) { v.to_i }
                            when :symbol
                              ->(v) { v.to_sym }
                            when :array
                              ->(v) { v.split(/\s*,\s*/) }
                            else
                              raise(ArgumentError, "not sure how to revive #{type} for #{method}")
                            end
        reviver_map[name] = method
      end

      def self.subconfig(prefix, parent: [], &block)
        raise(ArgumentError, "block required") unless block

        prefix = prefix.to_sym
        path   = parent + [prefix]

        node = subconfigs
        path.each do |p|
          node[p] ||= {}
          node    = node[p]
        end

        define_method(prefix) { SubconfigProxy.new(self, path) } unless method_defined?(prefix)

        collector = Module.new do
          def self.collected
            @collected ||= []
          end

          def self.config(name, type = :string, env: true, file: true, required: false, blank: false, &block)
            collected << [:config, name, type, env, file, required, blank, block]
          end

          def self.reviver(name, type = nil, &block)
            collected << [:reviver, name, type, block]
          end

          def self.subconfig(name, &block)
            collected << [:subconfig, name, block]
          end
        end

        collector.module_eval(&block)

        collector.collected.each do |kind, name, *args|
          case kind
          when :config
            full = (path + [name]).join("_").to_sym
            config(full, args[0], env: args[1], file: args[2], required: args[3], blank: args[4], &args[5])
          when :reviver
            full = (path + [name]).join("_").to_sym
            reviver(full, args[0], &args[1])
          when :subconfig
            subconfig(name, parent: path, &args[0])
          end
        end
      end

      # Called with (name, value) for each unused <prefix>_ variable, by check_unused_env! and
      # ensure_required_set!. Options are usually defined after this, so it can't run right away.
      def self.on_unused_env(&block)
        raise(ArgumentError, "block required") unless block

        self.unused_env_handler = block
      end

      def self.check_unused_env!
        return if unused_env_handler.nil?

        unused_env.each { |name| unused_env_handler.call(name, ENV.fetch(name)) }
      end

      def self.ensure_required_set!
        check_unused_env!
        unset = []
        required.each do |name|
          value = begin
            instance.public_send(name)
          rescue StandardError, NotImplementedError
            nil
          end
          unset << name if value.blank?
        end

        raise("Missing required configuration options: #{unset.join(', ')}") if unset.any?
      end

      # <prefix>_ variables in ENV that no option reads, e.g. typos or options that were removed.
      # Variables for `env: false` options are included, since they're ignored.
      def self.unused_env
        known = list.each_with_object(Set.new) do |name, set|
          next unless env_set.fetch(name, true)

          key = "#{env_name}_#{name.to_s.upcase}"
          set << key
          set << "#{key}_FILE" if file_set.fetch(name, true)
        end

        ENV.keys.select { |key| key.start_with?("#{env_name}_") }.reject { |key| known.include?(key) }.sort
      end

      def present?(*names)
        names.flatten.all? { |name| public_send(name).present? }
      end

      class SubconfigProxy
        def initialize(owner, path)
          @owner = owner
          @path  = path
        end

        def method_missing(name, *, &)
          name      = name.to_sym
          full_path = @path + [name]

          flat = full_path.join("_").to_sym
          return @owner.public_send(flat, *, &) if @owner.respond_to?(flat)

          return SubconfigProxy.new(@owner, full_path) if subconfig_path?(full_path)

          super
        end

        def respond_to_missing?(name, include_private = false)
          name = name.to_sym
          flat = (@path + [name]).join("_").to_sym

          @owner.respond_to?(flat, include_private) ||
            subconfig_path?(@path + [name]) ||
            super
        end

        private

        def subconfig_path?(path)
          node = @owner.subconfigs
          path.each do |p|
            return false unless node.key?(p)

            node = node[p]
          end
          true
        end
      end
    end
  end
end
