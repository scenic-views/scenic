require "rails"

module Scenic
  # @api private
  module SchemaDumper
    def dump(stream)
      @search_path_before_dump = @connection.schema_search_path if dumping_each_schema?
      super
    end

    def tables(stream)
      super
      views(stream) unless more_schemas_to_dump?
    end

    def views(stream)
      views_in_database = with_search_path_before_dump { views_in_dumped_schemas }

      as_public_schema do
        dumpable_views_in_database = views_in_database.reject do |view|
          ignored?(view.name)
        end

        if dumpable_views_in_database.any?
          stream.puts
        end

        dumpable_views_in_database.each do |view|
          stream.puts(view.to_schema)
          indexes(view.name, stream)
        end
      end
    end

    private

    # Rails 8.1+ calls `tables` once per schema. Views can depend on views in
    # any schema, so they are dumped once, after the last schema's tables.
    def dumping_each_schema?
      defined?(@dump_schemas) && respond_to?(:schema_name, true)
    end

    def more_schemas_to_dump?
      dumping_each_schema? && schema_name != @dump_schemas.last
    end

    def views_in_dumped_schemas
      adapter = scenic_adapter
      return [] if adapter.nil?

      if dumping_each_schema?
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
    def with_search_path_before_dump(&)
      return yield unless dumping_each_schema?

      with_search_path(@search_path_before_dump, &)
    end

    # Scenic leaves `public` off view names, so indexes and `ignored?` see the
    # same search path and `schema_name` that Rails' loop has for `public`.
    def as_public_schema(&)
      return yield unless dumping_each_schema?

      current_schema_name = schema_name
      begin
        self.schema_name = "public"
        with_search_path("public", &)
      ensure
        self.schema_name = current_schema_name
      end
    end

    def with_search_path(search_path)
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
