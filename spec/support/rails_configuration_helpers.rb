module RailsConfigurationHelpers
  def with_affixed_tables(prefix: "", suffix: "")
    ActiveRecord::Base.table_name_prefix = prefix
    ActiveRecord::Base.table_name_suffix = suffix
    yield
  ensure
    ActiveRecord::Base.table_name_prefix = ""
    ActiveRecord::Base.table_name_suffix = ""
  end

  def with_ignored_tables(ignore_tables)
    original = ActiveRecord::SchemaDumper.ignore_tables
    ActiveRecord::SchemaDumper.ignore_tables = ignore_tables
    yield
  ensure
    ActiveRecord::SchemaDumper.ignore_tables = original
  end

  def with_dump_schemas(dump_schemas)
    original = ActiveRecord.dump_schemas
    ActiveRecord.dump_schemas = dump_schemas
    yield
  ensure
    ActiveRecord.dump_schemas = original
  end
end
