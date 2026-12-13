require "spec_helper"

class Search < ActiveRecord::Base; end

class SearchInAHaystack < ActiveRecord::Base
  self.table_name = '"search in a haystack"'
end

class SecondaryDatabaseRecord < ActiveRecord::Base
  self.abstract_class = true
  connects_to database: {writing: :secondary}
end

describe Scenic::SchemaDumper, :db do
  it "finds the private Rails state it uses to dump views once across schemas" do
    dumper = Search.connection.create_schema_dumper({})

    expect(dumper.instance_variable_defined?(:@dump_schemas)).to be true
    expect(dumper.respond_to?(:schema_name, true)).to be true
    expect(dumper.respond_to?(:relation_name, true)).to be true
  end

  it "dumps views from the dumped connection without consulting Scenic.database" do
    Search.connection.create_view :searches, sql_definition: "SELECT 'needle'::text AS haystack"
    allow(Scenic).to receive(:database).and_raise(Scenic::UnknownDatabaseError)
    stream = StringIO.new

    dump_schema(stream)

    expect(stream.string).to include('create_view "searches"')
  end

  it "dumps views through the adapter configured for the dumped database" do
    view = Scenic::View.new(name: "from_adapter", definition: "SELECT 1", materialized: false)
    configuration = Scenic::Configuration.new
    configuration.database = double("ThirdPartyAdapter", views: [view])
    allow(Scenic).to receive(:configuration).and_return(configuration)
    stream = StringIO.new

    dump_schema(stream)

    expect(stream.string).to include 'create_view "from_adapter"'
  end

  it "dumps no views from a connection Scenic's Postgres adapter can't read" do
    Search.connection.create_view :searches, sql_definition: "SELECT 'needle'::text AS haystack"
    allow(Search.connection).to receive(:adapter_name).and_return("SQLite")
    stream = StringIO.new

    dump_schema(stream)

    expect(stream.string).not_to include "create_view"
  end

  it "dumps only the secondary database's views from its pool" do
    Search.connection.create_view :searches, sql_definition: "SELECT 'needle'::text AS haystack"
    secondary = SecondaryDatabaseRecord.connection
    secondary.create_view :reports, sql_definition: "SELECT 1 AS total"
    stream = StringIO.new

    ActiveRecord::SchemaDumper.dump(SecondaryDatabaseRecord.connection_pool, stream)

    expect(stream.string).to include 'create_view "reports"'
    expect(stream.string).not_to include 'create_view "searches"'
  ensure
    secondary&.drop_view :reports
  end

  it "dumps a create_view for a view in the database" do
    view_definition = "SELECT 'needle'::text AS haystack"
    Search.connection.create_view :searches, sql_definition: view_definition
    stream = StringIO.new

    dump_schema(stream)

    output = stream.string

    expect(output).to include 'create_view "searches", sql_definition: <<-SQL'
    expect(output).to include view_definition

    Search.connection.drop_view :searches

    silence_stream($stdout) { eval(output) } # standard:disable Security/Eval

    expect(Search.first.haystack).to eq "needle"
  end

  it "accurately dumps create view statements with a regular expression" do
    view_definition = "SELECT 'needle'::text AS haystack WHERE 'a2z' ~ '\\d+'"
    Search.connection.create_view :searches, sql_definition: view_definition
    stream = StringIO.new

    dump_schema(stream)

    output = stream.string
    expect(output).to include "~ '\\\\d+'::text"

    Search.connection.drop_view :searches
    silence_stream($stdout) { eval(output) } # standard:disable Security/Eval

    expect(Search.first.haystack).to eq "needle"
  end

  it "dumps a create_view for a materialized view in the database" do
    view_definition = "SELECT 'needle'::text AS haystack"
    Search.connection.create_view :searches, materialized: true, sql_definition: view_definition
    stream = StringIO.new

    dump_schema(stream)

    output = stream.string

    expect(output).to include 'create_view "searches", materialized: true, sql_definition: <<-SQL'
    expect(output).to include view_definition
  end

  it "separates each view from its indexes and from the next view with a blank line" do
    Search.connection.execute(<<~SQL)
      CREATE MATERIALIZED VIEW aaa AS SELECT 1 AS n;
      CREATE INDEX index_aaa_on_n ON aaa (n);
      CREATE VIEW bbb AS SELECT 2 AS n;
      CREATE VIEW ccc AS SELECT 3 AS n;
    SQL
    stream = StringIO.new

    dump_schema(stream)

    expect(stream.string).to end_with(<<~RUBY)
        create_view "aaa", materialized: true, sql_definition: <<-SQL
            SELECT 1 AS n;
        SQL

        add_index "aaa", ["n"], name: "index_aaa_on_n"

        create_view "bbb", sql_definition: <<-SQL
            SELECT 2 AS n;
        SQL

        create_view "ccc", sql_definition: <<-SQL
            SELECT 3 AS n;
        SQL

      end
    RUBY
  end

  context "with views in non public schemas" do
    it "dumps a create_view including namespace for a view in the database" do
      view_definition = "SELECT 'needle'::text AS haystack"
      Search.connection.execute "CREATE SCHEMA scenic"
      Search.connection.create_view :"scenic.searches", sql_definition: view_definition
      stream = StringIO.new

      with_search_path("public, scenic") { dump_schema(stream) }

      output = stream.string
      expect(output).to include 'create_view "scenic.searches",'

      Search.connection.drop_view :"scenic.searches"
    end

    it "dumps views without their schema when dumping one schema, as Rails does tables" do
      Search.connection.execute(<<~SQL)
        CREATE SCHEMA tenant;
        CREATE MATERIALIZED VIEW tenant.active_users AS SELECT 'a'::text AS email;
        CREATE INDEX index_active_users_on_email ON tenant.active_users (email);
      SQL
      stream = StringIO.new

      with_search_path("tenant") { dump_schema(stream) }

      expect(dumped_view_names(stream.string)).to eq %w[active_users]
      expect(stream.string).to include 'add_index "active_users", ["email"]'
      Search.connection.execute("DROP SCHEMA tenant CASCADE")
      with_search_path("tenant") do
        silence_stream($stdout) { eval(stream.string) } # standard:disable Security/Eval
      end
      expect(Search.connection.index_exists?("tenant.active_users", :email)).to be true
    end

    it "qualifies views in several dumped schemas the way Rails qualifies tables" do
      Search.connection.execute(<<~SQL)
        CREATE SCHEMA scenic;
        CREATE TABLE public.widgets (id integer);
        CREATE TABLE scenic.gadgets (id integer);
        CREATE VIEW public.searches AS SELECT 1 AS n;
        CREATE VIEW scenic.reports AS SELECT 1 AS n;
      SQL
      stream = StringIO.new

      with_search_path("scenic, public") { dump_schema(stream) }

      tables = stream.string.scan(/create_table "(.*?)"/).flatten
      expect(dumped_view_names(stream.string)).to contain_exactly(
        tables.find { |table| table.end_with?("widgets") }.sub("widgets", "searches"),
        tables.find { |table| table.end_with?("gadgets") }.sub("gadgets", "reports")
      )
    end

    it "sorts dependency order when views exist in a non-public schema" do
      Search.connection.execute("CREATE SCHEMA IF NOT EXISTS scenic")
      Search.connection.execute("CREATE VIEW scenic.apples AS SELECT 1;")
      Search.connection.execute("CREATE VIEW scenic.bananas AS SELECT 2;")
      Search.connection.execute("CREATE OR REPLACE VIEW scenic.apples AS SELECT * FROM scenic.bananas;")
      stream = StringIO.new

      with_search_path("public, scenic") { dump_schema(stream) }
      views = stream.string.lines.grep(/create_view/).map do |view_line|
        view_line.match('create_view "(?<name>.*)"')[:name]
      end
      expect(views).to eq(%w[scenic.bananas scenic.apples])

      Search.connection.execute("DROP SCHEMA IF EXISTS scenic CASCADE")
    end

    it "sorts dependencies between views in different schemas on the search path" do
      Search.connection.execute(<<~SQL)
        CREATE SCHEMA analytics;
        CREATE SCHEMA raw;
        CREATE VIEW raw.events AS SELECT 1 AS n;
        CREATE VIEW analytics.report AS SELECT n FROM raw.events;
      SQL
      stream = StringIO.new

      with_search_path("public, analytics, raw") { dump_schema(stream) }

      expect(dumped_view_names(stream.string)).to eq %w[raw.events analytics.report]
      Search.connection.execute("DROP SCHEMA analytics CASCADE; DROP SCHEMA raw CASCADE")
      with_search_path("public, analytics, raw") do
        silence_stream($stdout) { eval(stream.string) } # standard:disable Security/Eval
      end
      expect(Search.connection.select_value("SELECT n FROM analytics.report")).to eq 1
    end

    it "sorts dependencies between views in different schemas when dumping all schemas" do
      Search.connection.execute(<<~SQL)
        CREATE SCHEMA analytics;
        CREATE SCHEMA raw;
        CREATE VIEW raw.events AS SELECT 1 AS n;
        CREATE VIEW analytics.report AS SELECT n FROM raw.events;
      SQL
      stream = StringIO.new

      with_dump_schemas(:all) { dump_schema(stream) }

      expect(dumped_view_names(stream.string)).to eq %w[raw.events analytics.report]
      Search.connection.execute("DROP SCHEMA analytics CASCADE; DROP SCHEMA raw CASCADE")
      silence_stream($stdout) { eval(stream.string) } # standard:disable Security/Eval
      expect(Search.connection.select_value("SELECT n FROM analytics.report")).to eq 1
    end

    it "dumps indexes on public materialized views alongside other schemas" do
      Search.connection.execute("CREATE SCHEMA scenic")
      Search.connection.create_view :searches,
        materialized: true,
        sql_definition: "SELECT 'needle'::text AS haystack"
      Search.connection.add_index :searches, :haystack
      stream = StringIO.new

      with_search_path("public, scenic") { dump_schema(stream) }

      Search.connection.drop_view :searches, materialized: true
      Search.connection.execute("DROP SCHEMA scenic CASCADE")
      silence_stream($stdout) { eval(stream.string) } # standard:disable Security/Eval
      expect(Search.connection.index_exists?(:searches, :haystack)).to be true
    end

    it "dumps indexes on public materialized views when public is off the search path" do
      Search.connection.create_view :searches,
        materialized: true,
        sql_definition: "SELECT 'needle'::text AS haystack"
      Search.connection.add_index :searches, :haystack
      Search.connection.execute("CREATE SCHEMA scenic")
      stream = StringIO.new

      with_search_path("scenic") { with_dump_schemas(:all) { dump_schema(stream) } }

      expect(stream.string).to include 'add_index "public.searches", ["haystack"]'
    end

    it "skips ignored views in other schemas when dumping all schemas" do
      Search.connection.execute(<<~SQL)
        CREATE SCHEMA raw;
        CREATE VIEW raw.events AS SELECT 1 AS n;
        CREATE VIEW kept AS SELECT 1 AS n;
      SQL
      stream = StringIO.new

      with_ignored_tables([/^raw\./]) { with_dump_schemas(:all) { dump_schema(stream) } }

      expect(dumped_view_names(stream.string).map { |name| name.delete_prefix("public.") })
        .to eq %w[kept]
    end

    it "ignores views in every schema by bare name, as Rails ignores tables" do
      Search.connection.execute(<<~SQL)
        CREATE SCHEMA raw;
        CREATE VIEW raw.events AS SELECT 1 AS n;
        CREATE VIEW events AS SELECT 1 AS n;
        CREATE VIEW kept AS SELECT 1 AS n;
      SQL
      stream = StringIO.new

      with_ignored_tables(%w[events]) { with_dump_schemas(:all) { dump_schema(stream) } }

      expect(dumped_view_names(stream.string).map { |name| name.delete_prefix("public.") })
        .to eq %w[kept]
    end

    it "dumps no views when no dumped schema exists" do
      Search.connection.create_view :searches, sql_definition: "SELECT 'needle'::text AS haystack"
      stream = StringIO.new

      with_dump_schemas("missing") { dump_schema(stream) }

      expect(dumped_view_names(stream.string)).to be_empty
    end
  end

  it "handles active record table name prefixes and suffixes" do
    with_affixed_tables(prefix: "a_", suffix: "_z") do
      view_definition = "SELECT 'needle'::text AS haystack"
      Search.connection.create_view :a_searches_z, sql_definition: view_definition
      stream = StringIO.new

      dump_schema(stream)

      output = stream.string

      expect(output).to include 'create_view "searches"'
    end
  end

  it "ignores tables internal to Rails" do
    Search.connection.enable_extension "pg_stat_statements"
    view_definition = "SELECT 'needle'::text AS haystack"
    Search.connection.create_view :searches, sql_definition: view_definition
    stream = StringIO.new

    dump_schema(stream)

    output = stream.string

    expect(output).to include 'create_view "searches"'
    expect(output).not_to include "pg_stat_statements_info"
    expect(output).not_to include "schema_migrations"
  end

  context "with views using unexpected characters in name" do
    it "dumps a create_view for a view in the database" do
      view_definition = "SELECT 'needle'::text AS haystack"
      Search.connection.create_view '"search in a haystack"', sql_definition: view_definition
      stream = StringIO.new

      dump_schema(stream)

      output = stream.string
      expect(output).to include 'create_view "\"search in a haystack\"",'
      expect(output).to include view_definition

      Search.connection.drop_view :'"search in a haystack"'

      silence_stream($stdout) { eval(output) } # standard:disable Security/Eval

      expect(SearchInAHaystack.take.haystack).to eq "needle"
    end
  end

  context "with views using unexpected characters, name including namespace" do
    it "dumps a create_view for a view in the database" do
      view_definition = "SELECT 'needle'::text AS haystack"
      Search.connection.execute("CREATE SCHEMA scenic")
      Search.connection.create_view 'scenic."search in a haystack"',
        sql_definition: view_definition
      stream = StringIO.new

      with_search_path("public, scenic") { dump_schema(stream) }

      output = stream.string
      expect(output).to include 'create_view "scenic.\"search in a haystack\"",'
      expect(output).to include view_definition

      Search.connection.drop_view :'scenic."search in a haystack"'

      case ActiveRecord.gem_version
      when Gem::Requirement.new(">= 7.1")
        Search.connection.drop_schema "scenic"
      end

      silence_stream($stdout) { eval(output) } # standard:disable Security/Eval

      haystack = Search.connection.select_value(
        'SELECT haystack FROM scenic."search in a haystack"'
      )
      expect(haystack).to eq "needle"
    end
  end

  def dumped_view_names(schema)
    schema.scan(/create_view "(.*?)"/).flatten
  end
end
