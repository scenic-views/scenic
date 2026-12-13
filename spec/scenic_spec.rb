require "spec_helper"

describe Scenic do
  describe ".adapter_for" do
    def connectable_for(config_name, connection:)
      db_config = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env, name: config_name)
      Struct.new(:connection, :connection_db_config).new(connection, db_config)
    end

    def configure_scenic(databases)
      configuration = Scenic::Configuration.new
      databases.each { |name, adapter| configuration.databases[name] = adapter }
      allow(Scenic).to receive(:configuration).and_return(configuration)
    end

    it "binds the adapter configured for the connectable's database to its connection" do
      custom_adapter_class = Class.new(Scenic::Adapters::Postgres)
      configure_scenic(primary: custom_adapter_class.new)
      model_connection = double("connection", transaction_open?: true)

      adapter = Scenic.adapter_for(connectable_for("primary", connection: model_connection))

      expect(adapter).to be_a custom_adapter_class
      expect(adapter.transaction_open?).to be true
    end

    it "leaves the configured adapter bound to its own connectable" do
      configured_adapter = Scenic::Adapters::Postgres.new
      configure_scenic(primary: configured_adapter)

      Scenic.adapter_for(
        connectable_for("primary", connection: double("connection", transaction_open?: true))
      )

      expect(configured_adapter.transaction_open?).to be false
    end

    it "uses a configured adapter that can't be rebound as it is" do
      third_party_adapter = double("ThirdPartyAdapter")
      configure_scenic(primary: third_party_adapter)

      adapter = Scenic.adapter_for(connectable_for("primary", connection: double("connection")))

      expect(adapter).to be third_party_adapter
    end

    it "builds a Postgres adapter for a database with no configured adapter" do
      configure_scenic({})
      model_connection = double("connection", transaction_open?: true)

      adapter = Scenic.adapter_for(connectable_for("secondary", connection: model_connection))

      expect(adapter).to be_a Scenic::Adapters::Postgres
      expect(adapter.transaction_open?).to be true
    end
  end
end
