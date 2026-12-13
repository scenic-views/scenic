module Scenic
  module Adapters
    class Postgres
      # Fetches defined views from the postgres connection.
      # @api private
      class Views
        # Quotes a schema or view name only when Postgres needs it to.
        def self.identifier(name)
          return name if /\A[a-zA-Z_][a-zA-Z0-9_]*\z/.match?(name)

          PG::Connection.quote_ident(name)
        end

        def initialize(connection, schemas: nil)
          @connection = connection
          @schemas = schemas
        end

        # All of the views that this connection has defined, sorted according to
        # dependencies between the views to facilitate dumping and loading.
        #
        # This will include materialized views if those are supported by the
        # connection.
        #
        # @return [Array<Scenic::View>]
        def all
          views = views_from_postgres.to_h do |result|
            [result.values_at("namespace", "viewname"), to_scenic_view(result)]
          end

          sorted_relations(views).filter_map { |relation| views[relation] }
        end

        private

        # Relations are [schema, name] pairs, so views of the same name in
        # different schemas stay apart.
        def sorted_relations(views)
          graph = TSortableHash.new

          connection.select_all(DEPENDENT_SQL, "Scenic", [schemas_bind]).each do |dependency|
            dependent = dependency.values_at("dependent_schema", "dependent_view")
            source = dependency.values_at("source_schema", "source_table")
            (graph[dependent] ||= []) << source
            graph[source] ||= []
          end

          views.sort_by { |_relation, view| view.name }.each do |relation, _view|
            graph[relation] ||= []
          end

          graph.tsort
        end

        attr_reader :connection, :schemas

        # With no schemas given, the queries fall back to the search path.
        def schemas_bind
          type = ActiveRecord::ConnectionAdapters::PostgreSQL::OID::Array.new(ActiveRecord::Type::String.new)
          ActiveRecord::Relation::QueryAttribute.new("schemas", schemas, type)
        end

        # Query for the dependencies between views
        DEPENDENT_SQL = <<~SQL.freeze
          SELECT distinct dependent_ns.nspname AS dependent_schema
          , dependent_view.relname AS dependent_view
          , source_ns.nspname AS source_schema
          , source_table.relname AS source_table
          FROM pg_depend
          JOIN pg_rewrite ON pg_depend.objid = pg_rewrite.oid
          JOIN pg_class as dependent_view ON pg_rewrite.ev_class = dependent_view.oid
          JOIN pg_class as source_table ON pg_depend.refobjid = source_table.oid
          JOIN pg_namespace dependent_ns ON dependent_ns.oid = dependent_view.relnamespace
          JOIN pg_namespace source_ns ON source_ns.oid = source_table.relnamespace
          WHERE dependent_ns.nspname = ANY (COALESCE($1::name[], current_schemas(false)))
          AND source_ns.nspname = ANY (COALESCE($1::name[], current_schemas(false)))
          AND source_table.oid != dependent_view.oid
          AND source_table.relkind IN ('m', 'v') AND dependent_view.relkind IN ('m', 'v')
          ORDER BY dependent_view.relname;
        SQL
        private_constant :DEPENDENT_SQL

        class TSortableHash < Hash
          include TSort

          alias_method :tsort_each_node, :each_key
          def tsort_each_child(node, &)
            fetch(node).each(&)
          end
        end
        private_constant :TSortableHash

        def views_from_postgres
          connection.select_all(<<-SQL, "Scenic", [schemas_bind])
            SELECT
              c.relname as viewname,
              pg_get_viewdef(c.oid) AS definition,
              c.relkind AS kind,
              n.nspname AS namespace
            FROM pg_class c
              LEFT JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE
              c.relkind IN ('m', 'v')
              AND c.relname NOT IN (SELECT extname FROM pg_extension)
              AND c.relname != 'pg_stat_statements_info'
              AND n.nspname = ANY (COALESCE($1::name[], current_schemas(false)))
            ORDER BY c.oid
          SQL
        end

        def to_scenic_view(result)
          Scenic::View.new(
            name: namespaced_view_name(result),
            definition: result["definition"].strip,
            materialized: result["kind"] == "m"
          )
        end

        def namespaced_view_name(result)
          namespace, viewname = result.values_at("namespace", "viewname")

          if namespace != "public"
            "#{pg_identifier(namespace)}.#{pg_identifier(viewname)}"
          else
            pg_identifier(viewname)
          end
        end

        def pg_identifier(name)
          self.class.identifier(name)
        end
      end
    end
  end
end
