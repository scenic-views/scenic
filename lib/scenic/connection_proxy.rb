module Scenic
  # Lets an Active Record connection stand in for a model class as the
  # connectable an adapter is bound to.
  #
  # @api private
  ConnectionProxy = Data.define(:connection) do
    def connection_db_config
      connection.pool.db_config
    end
  end
end
