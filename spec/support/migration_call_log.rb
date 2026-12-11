class MigrationCallLog
  attr_reader :calls

  def initialize
    @calls = []
  end

  def method_missing(name, *args, **kwargs)
    @calls << [name, args, kwargs]
  end

  def respond_to_missing?(*)
    true
  end
end
