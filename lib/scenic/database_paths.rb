module Scenic
  # Maps Active Record database configurations to Scenic database names and to
  # the paths Scenic reads view definitions from and writes migrations to.
  #
  # @api private
  module DatabasePaths
    DEFAULT = :default

    # Rails' primary config, and configs that run the primary's migrations
    # (such as shards), are Scenic's `:default` database.
    def self.database_for(db_config)
      return DEFAULT if db_config.nil? || runs_primary_migrations?(db_config)

      db_config.name.to_sym
    end

    def self.database_named(name)
      return DEFAULT if default?(name)

      config = db_config(name)
      config ? database_for(config) : name.to_sym
    end

    def self.views_path(database)
      if default?(database)
        Rails.root.join("db/views")
      else
        Rails.root.join(configured_views_path(database) || "db/#{database}_views")
      end
    end

    def self.migrations_path(database)
      return "db/migrate" if default?(database)

      configured_migrations_path(database) || "db/migrate"
    end

    def self.default?(database)
      database.nil? || database.to_sym == DEFAULT
    end

    def self.runs_primary_migrations?(db_config)
      primary = primary_config
      primary.nil? ||
        db_config.name == primary.name ||
        migrations_path_for(db_config) == migrations_path_for(primary)
    end

    def self.migrations_path_for(db_config)
      Array(db_config.migrations_paths).first || "db/migrate"
    end

    def self.configured_views_path(database)
      Array(db_config(database)&.configuration_hash&.dig(:views_paths)).first
    end

    def self.configured_migrations_path(database)
      Array(db_config(database)&.migrations_paths).first
    end

    # Matches Rails' rule: the config named "primary", or else the first one.
    def self.primary_config
      configs.find { |config| config.name == "primary" } || configs.first
    end

    def self.db_config(database)
      return primary_config if default?(database)

      configs.find { |config| config.name == database.to_s }
    end

    def self.configs
      ActiveRecord::Base.configurations.configs_for(env_name: Rails.env)
    end

    private_class_method :runs_primary_migrations?, :migrations_path_for,
      :configured_views_path, :configured_migrations_path, :primary_config,
      :db_config, :configs
  end
end
