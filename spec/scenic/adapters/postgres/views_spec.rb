require "spec_helper"

module Scenic
  module Adapters
    describe Postgres::Views, :db do
      it "returns scenic view objects for plain old views" do
        connection = ActiveRecord::Base.connection
        connection.execute <<-SQL
          CREATE VIEW children AS SELECT text 'Elliot' AS name
        SQL

        views = Postgres::Views.new(connection).all
        first = views.first

        expect(views.size).to eq 1
        expect(first.name).to eq "children"
        expect(first.materialized).to be false
        expect(first.definition).to eq "SELECT 'Elliot'::text AS name;"
      end

      it "sorts view dependencies through the given connection, not Scenic.database" do
        connection = ActiveRecord::Base.connection
        connection.execute("CREATE VIEW zebras AS SELECT 1 AS stripes")
        connection.execute("CREATE VIEW aardvarks AS SELECT * FROM zebras")
        allow(Scenic).to receive(:database).and_raise(Scenic::UnknownDatabaseError)

        views = Postgres::Views.new(connection).all

        expect(views.map(&:name)).to eq %w[zebras aardvarks]
      end

      it "returns scenic view objects for materialized views" do
        connection = ActiveRecord::Base.connection
        connection.execute <<-SQL
          CREATE MATERIALIZED VIEW children AS SELECT text 'Owen' AS name
        SQL

        views = Postgres::Views.new(connection).all
        first = views.first

        expect(views.size).to eq 1
        expect(first.name).to eq "children"
        expect(first.materialized).to be true
        expect(first.definition).to eq "SELECT 'Owen'::text AS name;"
      end

      it "returns views in the given schemas, sorted across schemas" do
        connection = ActiveRecord::Base.connection
        connection.execute <<-SQL
          CREATE SCHEMA analytics;
          CREATE SCHEMA raw;
          CREATE VIEW raw.events AS SELECT 1 AS n;
          CREATE VIEW analytics.report AS SELECT n FROM raw.events;
        SQL

        views = Postgres::Views.new(connection, schemas: %w[analytics raw]).all

        expect(views.map(&:name)).to eq %w[raw.events analytics.report]
        expect(views.last.definition).to include "FROM raw.events"
      end

      it "sorts a view after a view of the same name in another schema" do
        connection = ActiveRecord::Base.connection
        connection.execute <<-SQL
          CREATE SCHEMA analytics;
          CREATE SCHEMA raw;
          CREATE VIEW raw.events AS SELECT 1 AS n;
          CREATE VIEW analytics.events AS SELECT n FROM raw.events;
        SQL

        views = Postgres::Views.new(connection, schemas: %w[analytics raw]).all

        expect(views.map(&:name)).to eq %w[raw.events analytics.events]
      end

      it "keeps views of the same name in different schemas apart" do
        connection = ActiveRecord::Base.connection
        connection.execute <<-SQL
          CREATE VIEW foo AS SELECT 1 AS n;
          CREATE SCHEMA other;
          CREATE VIEW other.foo AS SELECT 2 AS n;
          CREATE VIEW other.bar AS SELECT n FROM other.foo;
        SQL

        views = Postgres::Views.new(connection, schemas: %w[public other]).all

        definitions = views.to_h { |view| [view.name, view.definition] }
        expect(definitions.keys).to contain_exactly("foo", "other.foo", "other.bar")
        expect(definitions.keys.index("other.foo")).to be < definitions.keys.index("other.bar")
        expect(definitions["foo"]).to include "1 AS n"
        expect(definitions["other.foo"]).to include "2 AS n"
      end
    end
  end
end
