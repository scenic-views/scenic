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
      outside_schema_loop do
        dumpable_views_in_database = views_in_dumped_schemas.reject do |view|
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
      if dumping_each_schema?
        Scenic.database.views(schemas: @dump_schemas)
      else
        Scenic.database.views
      end
    end

    # Definitions are rendered against the search path that `db:schema:load`
    # uses. Scenic leaves `public` off view names, which `relation_name` needs.
    def outside_schema_loop
      return yield unless dumping_each_schema?

      search_path, current_schema_name = @connection.schema_search_path, schema_name
      begin
        @connection.schema_search_path = @search_path_before_dump
        self.schema_name = "public"
        yield
      ensure
        @connection.schema_search_path = search_path
        self.schema_name = current_schema_name
      end
    end
  end
end
