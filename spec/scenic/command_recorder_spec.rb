require "spec_helper"

describe Scenic::CommandRecorder do
  describe "#create_view" do
    it "records the created view" do
      recorder.create_view :greetings

      expect(replayed_commands).to eq [[:create_view, [:greetings], {}]]
    end

    it "reverts to drop_view when not passed a version" do
      recorder.revert { recorder.create_view :greetings }

      expect(replayed_commands).to eq [[:drop_view, [:greetings], {}]]
    end

    it "reverts to drop_view when passed a version" do
      recorder.revert { recorder.create_view :greetings, version: 2 }

      expect(replayed_commands).to eq [[:drop_view, [:greetings], {}]]
    end

    it "reverts materialized views appropriately" do
      recorder.revert { recorder.create_view :greetings, materialized: true }

      expect(replayed_commands).to eq [
        [:drop_view, [:greetings], {materialized: true}]
      ]
    end

    it "preserves the database kwarg when reverting to drop_view" do
      recorder.revert { recorder.create_view :greetings, database: :secondary }

      expect(replayed_commands).to eq [[:drop_view, [:greetings], {database: :secondary}]]
    end
  end

  describe "#drop_view" do
    it "records the dropped view" do
      recorder.drop_view :users

      expect(replayed_commands).to eq [[:drop_view, [:users], {}]]
    end

    it "reverts to create_view with specified revert_to_version" do
      recorder.revert { recorder.drop_view :users, revert_to_version: 3 }

      expect(replayed_commands).to eq [[:create_view, [:users], {version: 3}]]
    end

    it "preserves the database kwarg through inversion" do
      recorder.revert { recorder.drop_view :users, revert_to_version: 3, database: :secondary }

      expect(replayed_commands).to eq [[:create_view, [:users], {version: 3, database: :secondary}]]
    end

    it "raises when reverting without revert_to_version set" do
      expect { recorder.revert { recorder.drop_view :users, another_argument: 1 } }
        .to raise_error(ActiveRecord::IrreversibleMigration)
    end
  end

  describe "#update_view" do
    it "records the updated view" do
      recorder.update_view :users, version: 2

      expect(replayed_commands).to eq [[:update_view, [:users], {version: 2}]]
    end

    it "reverts to update_view with the specified revert_to_version" do
      recorder.revert { recorder.update_view :users, version: 2, revert_to_version: 1 }

      expect(replayed_commands).to eq [[:update_view, [:users], {version: 1}]]
    end

    it "preserves the database kwarg through inversion" do
      recorder.revert { recorder.update_view :users, version: 2, revert_to_version: 1, database: :secondary }

      expect(replayed_commands).to eq [[:update_view, [:users], {version: 1, database: :secondary}]]
    end

    it "raises when reverting without revert_to_version set" do
      expect { recorder.revert { recorder.update_view :users, version: 42, another_argument: 1 } }
        .to raise_error(ActiveRecord::IrreversibleMigration)
    end

    it "reverts materialized views with no_data option appropriately" do
      recorder.revert do
        recorder.update_view :users, version: 2, revert_to_version: 1, materialized: {no_data: true}
      end

      expect(replayed_commands).to eq [
        [:update_view, [:users], {version: 1, materialized: {no_data: true}}]
      ]
    end

    it "reverts materialized views with side_by_side option appropriately" do
      recorder.revert do
        recorder.update_view :users, version: 2, revert_to_version: 1, materialized: {side_by_side: true}
      end

      expect(replayed_commands).to eq [
        [:update_view, [:users], {version: 1, materialized: {side_by_side: true}}]
      ]
    end
  end

  describe "#replace_view" do
    it "records the replaced view" do
      recorder.replace_view :users, version: 2

      expect(replayed_commands).to eq [[:replace_view, [:users], {version: 2}]]
    end

    it "reverts to replace_view with the specified revert_to_version" do
      recorder.revert { recorder.replace_view :users, version: 2, revert_to_version: 1 }

      expect(replayed_commands).to eq [[:replace_view, [:users], {version: 1}]]
    end

    it "preserves the database kwarg through inversion" do
      recorder.revert { recorder.replace_view :users, version: 2, revert_to_version: 1, database: :secondary }

      expect(replayed_commands).to eq [[:replace_view, [:users], {version: 1, database: :secondary}]]
    end

    it "raises when reverting without revert_to_version set" do
      expect { recorder.revert { recorder.replace_view :users, version: 42, another_argument: 1 } }
        .to raise_error(ActiveRecord::IrreversibleMigration)
    end
  end

  def recorder
    @recorder ||= ActiveRecord::Migration::CommandRecorder.new
  end

  def replayed_commands
    migration = MigrationCallLog.new
    recorder.replay(migration)
    migration.calls
  end
end
