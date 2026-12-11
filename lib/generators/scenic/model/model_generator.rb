require "rails/generators"
require "rails/generators/rails/model/model_generator"
require "generators/scenic/view/view_generator"
require "generators/scenic/materializable"

module Scenic
  module Generators
    # @api private
    class ModelGenerator < Rails::Generators::NamedBase
      include Scenic::Generators::Materializable

      source_root File.expand_path("templates", __dir__)

      def invoke_rails_model_generator
        invoke "model", [file_path.singularize], rails_model_options
      end

      def inject_model_methods
        if materialized? && generating?
          inject_into_class "app/models/#{file_path.singularize}.rb", class_name do
            evaluate_template("model.erb")
          end
        end
      end

      def invoke_view_generator
        invoke "scenic:view", [table_name], options
      end

      private

      # Rails' model generator makes a `<Name>Record` parent for any database.
      def rails_model_options
        model_options = options.merge(fixture_replacement: false, migration: false)
        if Scenic::DatabasePaths.default?(database)
          model_options.except("database")
        else
          model_options
        end
      end

      def evaluate_template(source)
        source = File.expand_path(find_in_source_paths(source.to_s))
        context = instance_eval("binding", __FILE__, __LINE__)

        erb = ERB.new(
          ::File.binread(source),
          trim_mode: "-",
          eoutvar: "@output_buffer"
        )

        erb.result(context)
      end

      def generating?
        behavior != :revoke
      end
    end
  end
end
