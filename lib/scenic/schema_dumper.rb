require "rails"

module Scenic
  # @api private
  module SchemaDumper
    def dump(stream)
      @search_path_before_dump = @connection.schema_search_path if scenic_dumping_each_schema?
      super
    end

    def tables(stream)
      super
      views(stream) unless scenic_more_schemas_to_dump?
    end

    def views(stream)
      views_in_database = scenic_with_search_path_before_dump { scenic_views_in_dumped_schemas }

      dumpable_views_in_database = views_in_database.reject { |view| scenic_ignored_view?(view) }

      if dumpable_views_in_database.any?
        stream.puts
      end

      dumpable_views_in_database.each do |view|
        scenic_dump_view(view, stream)
      end
    end

    private

    # Rails 8.1+ calls `tables` once per schema. Views can depend on views in
    # any schema, so they are dumped once, after the last schema's tables.
    def scenic_dumping_each_schema?
      defined?(@dump_schemas) && respond_to?(:schema_name, true)
    end

    def scenic_more_schemas_to_dump?
      scenic_dumping_each_schema? && schema_name != @dump_schemas.last
    end

    def scenic_views_in_dumped_schemas
      adapter = scenic_adapter
      return [] if adapter.nil?

      if scenic_dumping_each_schema?
        adapter.views(schemas: @dump_schemas)
      else
        adapter.views
      end
    end

    # Rails dumps every database through this module, including ones Scenic's
    # Postgres adapter can't read, such as a SQLite cache database.
    def scenic_adapter
      adapter = Scenic.adapter_for(Scenic::ConnectionProxy.new(@connection))
      return adapter unless adapter.is_a?(Scenic::Adapters::Postgres)

      adapter if @connection.adapter_name.match?(/postg/i)
    end

    # `pg_get_viewdef` only qualifies names that are off the search path, so
    # definitions are rendered against the path `db:schema:load` will use.
    def scenic_with_search_path_before_dump(&)
      return yield unless scenic_dumping_each_schema?

      scenic_with_search_path(@search_path_before_dump, &)
    end

    # Rails checks tables against the ignore list by bare name in each schema.
    # Qualified names, which 1.x matched, still work.
    def scenic_ignored_view?(view)
      return true if ignored?(view.name)
      return false unless scenic_dumping_each_schema?

      schema, name = scenic_schema_and_name(view.name)
      scenic_with_schema_name(schema) { ignored?(name) }
    end

    def scenic_dump_view(view, stream)
      return scenic_dump_view_as_named(view, stream) unless scenic_dumping_each_schema?

      schema, name = scenic_schema_and_name(view.name)
      scenic_within_schema(schema) do
        scenic_dump_view_as_named(scenic_view_named(view, relation_name(name)), stream)
      end
    end

    def scenic_dump_view_as_named(view, stream)
      stream.puts(view.to_schema)
      stream.puts
      indexes(view.name, stream)
    end

    # The Postgres adapter qualifies view names outside `public`.
    def scenic_schema_and_name(view_name)
      @dump_schemas.each do |schema|
        prefix = "#{Scenic::Adapters::Postgres::Views.identifier(schema)}."
        return [schema, view_name.delete_prefix(prefix)] if view_name.start_with?(prefix)
      end

      ["public", view_name]
    end

    def scenic_view_named(view, name)
      Scenic::View.new(name: name, definition: view.definition, materialized: view.materialized)
    end

    # Views are named with Rails' own `relation_name`, so they are qualified
    # exactly when tables in the same schema are.
    def scenic_within_schema(schema, &)
      scenic_with_schema_name(schema) { scenic_with_search_path(schema, &) }
    end

    def scenic_with_schema_name(schema)
      current_schema_name = schema_name
      begin
        self.schema_name = schema
        yield
      ensure
        self.schema_name = current_schema_name
      end
    end

    def scenic_with_search_path(search_path)
      current_search_path = @connection.schema_search_path
      begin
        @connection.schema_search_path = search_path
        yield
      ensure
        @connection.schema_search_path = current_search_path
      end
    end
  end
end
