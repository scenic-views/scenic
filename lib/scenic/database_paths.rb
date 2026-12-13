module Scenic
  # Maps Active Record database configurations to Scenic database names and to
  # the paths Scenic reads view definitions from and writes migrations to.
  #
  # @api private
  module DatabasePaths
    PRIMARY = :primary

    # Configs that run the same migrations (such as shards) are one Scenic
    # database, named for the first of them. The primary is always `:primary`.
    def self.database_for(db_config)
      return PRIMARY if db_config.nil? || runs_primary_migrations?(db_config)

      migrations_owner(db_config).name.to_sym
    end

    def self.database_named(name)
      return PRIMARY if primary?(name)

      config = db_config(name)
      config ? database_for(config) : name.to_sym
    end

    def self.views_path(database)
      if primary?(database)
        Rails.root.join("db/views")
      else
        Rails.root.join(configured_views_path(database) || "db/#{database}_views")
      end
    end

    # Matches the path Rails' own generators use for `--database`.
    def self.migrations_path(database)
      return default_migrations_path if primary?(database)

      configured_migrations_path(database) || default_migrations_path
    end

    # True for a non-primary config that runs the primary's migrations
    # because it has no `migrations_paths` of its own.
    def self.shares_primary_migrations?(name)
      config = db_config(name)
      !config.nil? && config != primary_config && runs_primary_migrations?(config)
    end

    def self.primary?(database)
      database.nil? || database.to_sym == PRIMARY
    end

    def self.runs_primary_migrations?(db_config)
      primary = primary_config(db_config.env_name)
      primary.nil? ||
        db_config.name == primary.name ||
        migrations_path_for(db_config) == migrations_path_for(primary)
    end

    def self.migrations_owner(db_config)
      path = migrations_path_for(db_config)
      configs(db_config.env_name).find { |config| migrations_path_for(config) == path } ||
        db_config
    end

    def self.migrations_path_for(db_config)
      Array(db_config.migrations_paths).first || "db/migrate"
    end

    def self.default_migrations_path
      Rails.application.config.paths["db/migrate"].to_ary.first
    end

    def self.configured_views_path(database)
      Array(db_config(database)&.configuration_hash&.dig(:views_paths)).first
    end

    def self.configured_migrations_path(database)
      Array(db_config(database)&.migrations_paths).first
    end

    # Matches Rails' rule: the config named "primary", or else the first one.
    def self.primary_config(env_name = Rails.env)
      env_configs = configs(env_name)
      env_configs.find { |config| config.name == "primary" } || env_configs.first
    end

    def self.db_config(database)
      return primary_config if primary?(database)

      configs.find { |config| config.name == database.to_s }
    end

    def self.configs(env_name = Rails.env)
      ActiveRecord::Base.configurations.configs_for(env_name: env_name)
    end

    private_class_method :runs_primary_migrations?, :migrations_owner, :migrations_path_for,
      :default_migrations_path,
      :configured_views_path, :configured_migrations_path, :primary_config,
      :db_config, :configs
  end
end
