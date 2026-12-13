module Scenic
  module Adapters
    class Postgres
      # Fetches indexes on objects from the Postgres connection.
      #
      # @api private
      class Indexes
        def initialize(connection:)
          @connection = connection
        end

        # Indexes on the provided object.
        #
        # @param name [String] The name of the object we want indexes from.
        # @return [Array<Scenic::Index>]
        def on(name)
          indexes_on(name).map { |result| index_from_database(name.to_s, result) }
        end

        private

        attr_reader :connection
        delegate :quote_table_name, to: :connection

        # `to_regclass` resolves the name as the DDL that follows will, against
        # the search path, so views in other schemas keep their indexes.
        def indexes_on(name)
          connection.select_all(<<-SQL, "Scenic", [relation_bind(name)])
            SELECT
              i.relname as index_name,
              pg_get_indexdef(d.indexrelid) AS definition
            FROM pg_class t
            INNER JOIN pg_index d ON t.oid = d.indrelid
            INNER JOIN pg_class i ON d.indexrelid = i.oid
            WHERE i.relkind = 'i'
              AND d.indisprimary = 'f'
              AND t.oid = to_regclass($1)
            ORDER BY i.relname
          SQL
        end

        def relation_bind(name)
          ActiveRecord::Relation::QueryAttribute.new(
            "name",
            quote_table_name(name),
            ActiveRecord::Type::String.new
          )
        end

        # The object keeps the name as given, schema included, so the index can
        # be renamed and retargeted in that schema.
        def index_from_database(name, result)
          Scenic::Index.new(
            object_name: name,
            index_name: result["index_name"],
            definition: result["definition"]
          )
        end
      end
    end
  end
end
