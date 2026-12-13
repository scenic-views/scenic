require "spec_helper"

module Scenic
  describe Configuration do
    after { restore_default_config }

    it "defaults the database adapter to postgres" do
      expect(Scenic.configuration.database).to be_a Adapters::Postgres
      expect(Scenic.database).to be_a Adapters::Postgres
    end

    it "allows the database adapter to be set" do
      adapter = double("Scenic Adapter")

      Scenic.configure do |config|
        config.database = adapter
      end

      expect(Scenic.configuration.database).to eq adapter
      expect(Scenic.database).to eq adapter
    end

    it "allows multiple database adapters to be configured" do
      secondary_adapter = double("Secondary Adapter")

      Scenic.configure do |config|
        config.databases[:secondary] = secondary_adapter
      end

      expect(Scenic.configuration.databases[:secondary]).to eq secondary_adapter
    end

    it "returns the specified database adapter via Scenic.database(name)" do
      secondary_adapter = double("Secondary Adapter")

      Scenic.configure do |config|
        config.databases[:secondary] = secondary_adapter
      end

      expect(Scenic.database(:secondary)).to eq secondary_adapter
    end

    it "treats string and symbol database names alike" do
      secondary_adapter = double("Secondary Adapter")

      Scenic.configure do |config|
        config.databases["secondary"] = secondary_adapter
      end

      expect(Scenic.database(:secondary)).to eq secondary_adapter
      expect(Scenic.database("secondary")).to eq secondary_adapter
      expect(Scenic.configuration.databases[:secondary]).to eq secondary_adapter
    end

    it "raises UnknownDatabaseError when database not found" do
      expect { Scenic.database(:nonexistent) }
        .to raise_error(
          Scenic::UnknownDatabaseError,
          /:nonexistent is not a configured Scenic database/
        )
    end

    it "database= sets the primary adapter" do
      adapter = double("Custom Adapter")

      Scenic.configure do |config|
        config.database = adapter
      end

      expect(Scenic.database).to eq adapter
      expect(Scenic.database(:primary)).to eq adapter
    end

    def restore_default_config
      Scenic.configuration = Configuration.new
    end
  end
end
