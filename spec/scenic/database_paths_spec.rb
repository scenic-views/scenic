require "spec_helper"

describe Scenic::DatabasePaths do
  def hash_config(name, env_name: Rails.env, **extra)
    ActiveRecord::DatabaseConfigurations::HashConfig.new(
      env_name,
      name,
      {adapter: "postgresql", database: "anything"}.merge(extra)
    )
  end

  describe ".database_for" do
    it "maps the config named primary to :primary" do
      primary = hash_config("primary")
      stub_database_configs(primary, hash_config("secondary", migrations_paths: "db/secondary_migrate"))

      expect(described_class.database_for(primary)).to eq :primary
    end

    it "maps the first config to :primary when none is named primary" do
      main = hash_config("main")
      stub_database_configs(main, hash_config("analytics", migrations_paths: "db/analytics_migrate"))

      expect(described_class.database_for(main)).to eq :primary
    end

    it "maps a shard that runs the primary's migrations to :primary" do
      shard = hash_config("primary_shard_one")
      stub_database_configs(hash_config("primary"), shard)

      expect(described_class.database_for(shard)).to eq :primary
    end

    it "maps a database with its own migrations to its name" do
      secondary = hash_config("secondary", migrations_paths: "db/secondary_migrate")
      stub_database_configs(hash_config("primary"), secondary)

      expect(described_class.database_for(secondary)).to eq :secondary
    end

    it "maps a shard of another database to that database" do
      shard = hash_config("animals_shard_one", migrations_paths: "db/animals_migrate")
      stub_database_configs(
        hash_config("primary"),
        hash_config("animals", migrations_paths: "db/animals_migrate"),
        shard
      )

      expect(described_class.database_for(shard)).to eq :animals
    end

    it "maps a config against the other configs of its own environment" do
      shard = hash_config(
        "animals_shard_one",
        migrations_paths: "db/animals_migrate",
        env_name: "development"
      )
      stub_database_configs(
        hash_config("primary"),
        hash_config("primary", env_name: "development"),
        hash_config("animals", migrations_paths: "db/animals_migrate", env_name: "development"),
        shard
      )

      expect(described_class.database_for(shard)).to eq :animals
    end

    it "maps nil to :primary" do
      expect(described_class.database_for(nil)).to eq :primary
    end
  end

  describe ".database_named" do
    it "maps primary and the primary config's name to :primary" do
      stub_database_configs(hash_config("main"))

      expect(described_class.database_named("primary")).to eq :primary
      expect(described_class.database_named(:main)).to eq :primary
      expect(described_class.database_named(nil)).to eq :primary
    end

    it "maps a database with its own migrations to its name" do
      stub_database_configs(
        hash_config("primary"),
        hash_config("secondary", migrations_paths: "db/secondary_migrate")
      )

      expect(described_class.database_named("secondary")).to eq :secondary
    end

    it "maps a shard's name to the database whose migrations it runs" do
      stub_database_configs(
        hash_config("primary"),
        hash_config("animals", migrations_paths: "db/animals_migrate"),
        hash_config("animals_shard_one", migrations_paths: "db/animals_migrate")
      )

      expect(described_class.database_named("animals_shard_one")).to eq :animals
    end

    it "passes through names that are not configured" do
      stub_database_configs(hash_config("primary"))

      expect(described_class.database_named(:warehouse)).to eq :warehouse
    end
  end

  describe ".views_path" do
    it "returns db/views for the primary database" do
      expect(described_class.views_path(:primary)).to eq Rails.root.join("db/views")
    end

    it "returns db/views for nil" do
      expect(described_class.views_path(nil)).to eq Rails.root.join("db/views")
    end

    it "returns db/<database>_views convention for non-default databases" do
      stub_database_configs(hash_config("primary"), hash_config("secondary"))

      expect(described_class.views_path(:secondary))
        .to eq Rails.root.join("db/secondary_views")
    end

    it "returns the configured views_paths when set in database.yml" do
      stub_database_configs(
        hash_config("primary"),
        hash_config("secondary", views_paths: "db/custom_views")
      )

      expect(described_class.views_path(:secondary))
        .to eq Rails.root.join("db/custom_views")
    end

    it "falls back to convention when the database is not configured" do
      stub_database_configs(hash_config("primary"))

      expect(described_class.views_path(:secondary))
        .to eq Rails.root.join("db/secondary_views")
    end
  end

  describe ".migrations_path" do
    it "returns db/migrate for the primary database" do
      stub_database_configs(hash_config("primary"))

      expect(described_class.migrations_path(:primary)).to eq "db/migrate"
    end

    it "returns db/migrate for nil" do
      stub_database_configs(hash_config("primary"))

      expect(described_class.migrations_path(nil)).to eq "db/migrate"
    end

    it "returns the configured migrations_paths when set in database.yml" do
      stub_database_configs(
        hash_config("primary"),
        hash_config("secondary", migrations_paths: "db/secondary_migrate")
      )

      expect(described_class.migrations_path(:secondary)).to eq "db/secondary_migrate"
    end

    it "falls back to db/migrate when migrations_paths is not set" do
      stub_database_configs(hash_config("primary"), hash_config("secondary"))

      expect(described_class.migrations_path(:secondary)).to eq "db/migrate"
    end
  end
end
