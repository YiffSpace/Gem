# frozen_string_literal: true

require("test_helper")

module YiffSpace
  module Concerns
    class MigrationHooksTest < ActiveSupport::TestCase
      test("hooks belong to the migration that registers them") do
        klass = migration_class { before { nil } }

        assert_equal(1, klass.migration_hooks[:before].size)
        assert_empty(migration_class.migration_hooks[:before])
      end

      test("before hooks run in order before the migration, after hooks in reverse after it") do
        calls = []
        klass = migration_class do
          before { calls << :before1 }
          before { calls << :before2 }
          after { calls << :after1 }
          after { calls << :after2 }
          define_method(:change) { calls << :change }
        end

        silence { klass.new.migrate(:up) }

        assert_equal(%i[before1 before2 change after2 after1], calls)
      end

      test("hooks run on the migration instance and get the direction") do
        calls = []
        klass = migration_class do
          before { |direction| calls << [self.class, direction] }
          after { |direction| calls << [self.class, direction] }
        end

        silence { klass.new.migrate(:down) }

        assert_equal([[klass, :down], [klass, :down]], calls)
      end

      test("after hooks run when the migration fails") do
        calls = []
        klass = migration_class do
          after { calls << :after }
          define_method(:change) { raise("boom") }
        end

        assert_raises(RuntimeError) { silence { klass.new.migrate(:up) } }
        assert_equal([:after], calls)
      end

      test("after hooks run after a rollback's inverted commands") do
        exists = nil
        klass = migration_class do
          after { exists = connection.table_exists?(:migration_hooks_widgets) }
          define_method(:change) { create_table(:migration_hooks_widgets) }
        end

        silence { klass.new.migrate(:up) }
        assert(exists)

        silence { klass.new.migrate(:down) }
        assert_not(exists)
      end

      private

      def migration_class(&block)
        Class.new(ActiveRecord::Migration[8.1]) do
          def change; end

          class_eval(&block) if block
        end
      end

      def silence(&)
        ActiveRecord::Migration.suppress_messages(&)
      end
    end
  end
end
