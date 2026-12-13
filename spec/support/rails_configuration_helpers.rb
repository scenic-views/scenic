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

  def stub_database_configs(*db_configs)
    allow(ActiveRecord::Base.configurations).to receive(:configs_for).and_call_original
    {Rails.env => []}.merge(db_configs.group_by(&:env_name)).each do |env_name, configs|
      allow(ActiveRecord::Base.configurations).to receive(:configs_for)
        .with(env_name: env_name)
        .and_return(configs)
    end
  end

  def with_dump_schemas(dump_schemas)
    original = ActiveRecord.dump_schemas
    ActiveRecord.dump_schemas = dump_schemas
    yield
  ensure
    ActiveRecord.dump_schemas = original
  end

  def with_singular_table_names
    original = ActiveRecord::Base.pluralize_table_names
    ActiveRecord::Base.pluralize_table_names = false
    yield
  ensure
    ActiveRecord::Base.pluralize_table_names = original
  end
end
