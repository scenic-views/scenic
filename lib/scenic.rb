require "scenic/configuration"
require "scenic/adapters/postgres"
require "scenic/command_recorder"
require "scenic/connection_proxy"
require "scenic/database_paths"
require "scenic/definition"
require "scenic/railtie"
require "scenic/schema_dumper"
require "scenic/statements"
require "scenic/unaffixed_name"
require "scenic/version"
require "scenic/view"
require "scenic/index"

# Scenic adds methods `ActiveRecord::Migration` to create and manage database
# views in Rails applications.
module Scenic
  # Hooks Scenic into Rails.
  #
  # Enables scenic migration methods, migration reversability, and `schema.rb`
  # dumping.
  def self.load
    ActiveRecord::ConnectionAdapters::AbstractAdapter.include Scenic::Statements
    ActiveRecord::Migration::CommandRecorder.include Scenic::CommandRecorder
    ActiveRecord::SchemaDumper.prepend Scenic::SchemaDumper
  end

  # Returns the Scenic adapter registered for the given database name.
  #
  # The `:default` adapter is always registered and defaults to an instance of
  # {Adapters::Postgres}. Other names are registered via {Scenic.configure}:
  #
  #     Scenic.configure do |config|
  #       config.databases[:secondary] = Scenic::Adapters::Postgres.new(SecondaryRecord)
  #     end
  #
  # @param name [Symbol] the database name (defaults to :default)
  # @raise [Scenic::UnknownDatabaseError] when `name` is not the default and is
  #   unregistered.
  # @return [Scenic::Adapters::Postgres] the database adapter
  def self.database(name = :default)
    configuration.database_adapter(name)
  end

  # Returns the Scenic adapter for the connectable's database, bound to the
  # connectable's connection.
  #
  # Generated materialized view models use this so that a model on a secondary
  # database refreshes through its own connection. The adapter is the one
  # registered for the connectable's database with {Scenic.configure}, or an
  # {Adapters::Postgres} when none is registered. Registered adapters that
  # respond to `with_connectable` are rebound to the connectable. Others are
  # returned as they are.
  #
  # @param connectable [#connection, #connection_db_config] typically an
  #   ActiveRecord model class
  # @return the database adapter
  def self.adapter_for(connectable)
    database = DatabasePaths.database_for(connectable.connection_db_config)
    adapter = configuration.databases[database]

    if adapter.nil?
      Adapters::Postgres.new(connectable)
    elsif adapter.respond_to?(:with_connectable)
      adapter.with_connectable(connectable)
    else
      adapter
    end
  end
end
