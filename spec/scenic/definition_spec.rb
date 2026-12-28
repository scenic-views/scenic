require "spec_helper"

module Scenic
  describe Definition do
    describe "to_sql" do
      it "returns the content of a view definition" do
        sql_definition = "SELECT text 'Hi' as greeting"
        allow(File).to receive(:read).and_return(sql_definition)

        definition = Definition.new("searches", 1)

        expect(definition.to_sql).to eq sql_definition
      end

      it "says which definition to create when the file is missing" do
        definition = Definition.new("searches", 2, database: :secondary)

        expect do
          definition.to_sql
        end.to raise_error(
          Errno::ENOENT,
          "Create db/secondary_views/searches_v02.sql with the view query before migrating."
        )
      end

      it "raises an error if the file is empty" do
        allow(File).to receive(:read).and_return("")

        expect do
          Definition.new("searches", 1).to_sql
        end.to raise_error RuntimeError
      end
    end

    describe "path" do
      it "returns a sql file in db/views with padded version and view name" do
        expected = "db/views/searches_v01.sql"

        definition = Definition.new("searches", 1)

        expect(definition.path).to eq expected
      end

      it "handles schema qualified view names" do
        definition = Definition.new("non_public.searches", 1)

        expect(definition.path).to eq "db/views/non_public_searches_v01.sql"
      end

      it "handles active record view prefix and suffixing" do
        with_affixed_tables(prefix: "foo_", suffix: "_bar") do
          definition = Definition.new("foo_searches_bar", 1)

          expect(definition.path).to eq "db/views/searches_v01.sql"
        end
      end

      it "returns path in secondary_views for secondary database" do
        definition = Definition.new("analytics", 1, database: :secondary)

        expect(definition.path).to eq "db/secondary_views/analytics_v01.sql"
      end

      it "returns path in views for default database" do
        definition = Definition.new("analytics", 1, database: :primary)

        expect(definition.path).to eq "db/views/analytics_v01.sql"
      end

      it "returns path in views for nil database" do
        definition = Definition.new("analytics", 1, database: nil)

        expect(definition.path).to eq "db/views/analytics_v01.sql"
      end

      it "handles custom database names in path" do
        definition = Definition.new("reports", 5, database: :warehouse)

        expect(definition.path).to eq "db/warehouse_views/reports_v05.sql"
      end

      it "uses views_paths configured in database.yml" do
        secondary_config = ActiveRecord::DatabaseConfigurations::HashConfig.new(
          Rails.env,
          "secondary",
          {adapter: "postgresql", database: "x", views_paths: "db/custom_views"}
        )
        primary_config = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env, name: "primary")
        stub_database_configs(primary_config, secondary_config)

        definition = Definition.new("analytics", 1, database: :secondary)

        expect(definition.path).to eq "db/custom_views/analytics_v01.sql"
      end
    end

    describe "full_path" do
      it "joins the path with Rails.root" do
        definition = Definition.new("searches", 15)

        expect(definition.full_path).to eq Rails.root.join(definition.path)
      end
    end

    describe "version" do
      it "pads the version number with 0" do
        definition = Definition.new(:_, 1)

        expect(definition.version).to eq "01"
      end

      it "doesn't pad more than 2 characters" do
        definition = Definition.new(:_, 15)

        expect(definition.version).to eq "15"
      end
    end
  end
end
