require "scenic/command_recorder/statement_arguments"

module Scenic
  # @api private
  module CommandRecorder
    def create_view(*args, **options)
      record_scenic_statement(:create_view, args, options)
    end

    def drop_view(*args, **options)
      record_scenic_statement(:drop_view, args, options)
    end

    def update_view(*args, **options)
      record_scenic_statement(:update_view, args, options)
    end

    def replace_view(*args, **options)
      record_scenic_statement(:replace_view, args, options)
    end

    def invert_create_view(args, options = nil)
      drop_view_args = StatementArguments.new(args, options).remove_version
      scenic_command(:drop_view, drop_view_args)
    end

    def invert_drop_view(args, options = nil)
      perform_scenic_inversion(:create_view, args, options)
    end

    def invert_update_view(args, options = nil)
      perform_scenic_inversion(:update_view, args, options)
    end

    def invert_replace_view(args, options = nil)
      perform_scenic_inversion(:replace_view, args, options)
    end

    private

    def perform_scenic_inversion(method, args, options)
      scenic_args = StatementArguments.new(args, options)

      if scenic_args.revert_to_version.nil?
        message = "#{method} is reversible only if given a revert_to_version"
        raise ActiveRecord::IrreversibleMigration, message
      end

      scenic_command(method, scenic_args.invert_version)
    end

    def record_scenic_statement(command, args, options)
      if scenic_separate_keyword_arguments?
        record(command, args, options)
      else
        record(command, StatementArguments.new(args, options).to_a)
      end
    end

    def scenic_command(method, scenic_args)
      if scenic_separate_keyword_arguments?
        [method, [scenic_args.view], scenic_args.options]
      else
        [method, scenic_args.to_a]
      end
    end

    # Rails 8.2 records positional and keyword arguments separately:
    # https://github.com/rails/rails/pull/58239
    def scenic_separate_keyword_arguments?
      method(:record).arity == 3
    end
  end
end
