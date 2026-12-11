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
    end
  end
end
