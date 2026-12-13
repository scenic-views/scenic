module Scenic
  module Adapters
    class Postgres
      # Updates a view using the `side-by-side` strategy where the new view is
      # created and populated under a temporary name before the existing view is
      # dropped and the temporary view is renamed to the original name.
      class SideBySide
        def initialize(adapter:, name:, definition:, speaker: ActiveRecord::Migration.new)
          @adapter = adapter
          @name = name
          @definition = definition
          @temporary_name = TemporaryName.new(name).to_s
          @speaker = speaker
        end

        def update
          schema, relname = schema_and_relname
          temporary_view = "#{connection.quote_column_name(schema)}.#{connection.quote_column_name(temporary_name)}"

          adapter.create_materialized_view(temporary_view, definition)
          say "temporary materialized view '#{temporary_name}' has been created"

          IndexMigration
            .new(connection: adapter.connection, speaker: speaker)
            .migrate(from: name, to: temporary_view)

          adapter.drop_materialized_view(name)
          say "materialized view '#{name}' has been dropped"

          rename_materialized_view(temporary_view, relname)
          say "temporary materialized view '#{temporary_name}' has been renamed to '#{name}'"
        end

        private

        attr_reader :adapter, :name, :definition, :temporary_name, :speaker

        def connection
          adapter.connection
        end

        # The temporary view is created next to the original, which may be in a
        # schema off the search path.
        def schema_and_relname
          name_bind = ActiveRecord::Relation::QueryAttribute.new(
            "name",
            connection.quote_table_name(name),
            ActiveRecord::Type::String.new
          )
          connection.select_rows(<<~SQL, "Scenic", [name_bind]).first
            SELECT n.nspname, c.relname
            FROM pg_class c
            JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE c.oid = to_regclass($1)
          SQL
        end

        def rename_materialized_view(from, to)
          connection.execute(
            "ALTER MATERIALIZED VIEW #{connection.quote_table_name(from)} " \
            "RENAME TO #{connection.quote_column_name(to)}"
          )
        end

        def say(message)
          subitem = true
          speaker.say(message, subitem)
        end
      end
    end
  end
end
