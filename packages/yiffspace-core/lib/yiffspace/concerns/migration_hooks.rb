# frozen_string_literal: true

module YiffSpace
  module Concerns
    # Adds `before`/`after` to ActiveRecord::Migration, for setup and cleanup
    # that should wrap the whole migration in either direction, e.g.:
    #
    #   class AddWidgetLimitToConfig < ActiveRecord::Migration[8.1]
    #     after { Config.delete_cache }
    #
    #     def change
    #       add_column(:config, :widget_limit, :integer, null: false, default: 10)
    #     end
    #   end
    #
    # Hooks run on the migration instance and are given the direction (:up or :down). After hooks
    # run in reverse order of registration, and still run if the migration fails, so they can undo
    # what a before hook did. Unlike code at the end of `change`, an after hook runs after a
    # rollback's inverted commands rather than before them. Prepended into ActiveRecord::Migration
    # by YiffSpace::Engine.
    module MigrationHooks
      def self.prepended(base)
        base.extend(ClassMethods)
      end

      module ClassMethods
        def before(&block)
          migration_hooks[:before] << block
        end

        def after(&block)
          migration_hooks[:after] << block
        end

        def migration_hooks
          @migration_hooks ||= { before: [], after: [] }
        end
      end

      def exec_migration(conn, direction)
        hooks = self.class.migration_hooks
        hooks[:before].each { |hook| instance_exec(direction, &hook) }
        begin
          super
        ensure
          hooks[:after].reverse_each { |hook| instance_exec(direction, &hook) }
        end
      end
    end
  end
end
