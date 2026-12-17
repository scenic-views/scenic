lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "scenic/version"

Gem::Specification.new do |spec|
  spec.name = "scenic"
  spec.version = Scenic::VERSION
  spec.authors = ["Derek Prior", "Caleb Hearth"]
  spec.email = ["derekprior@gmail.com", "caleb@calebhearth.com"]
  spec.summary = "Support for database views in Rails migrations"
  spec.description = <<-DESCRIPTION
    Adds methods to ActiveRecord::Migration to create and manage database views
    in Rails
  DESCRIPTION
  spec.homepage = "https://github.com/scenic-views/scenic"
  spec.license = "MIT"

  spec.files = `git ls-files -z lib`.split("\x0") + ['CHANGELOG.md', 'LICENSE.txt', 'README.md']
  spec.require_paths = ["lib"]

  spec.metadata = {
    "changelog_uri" => "https://github.com/scenic-views/scenic/blob/main/NEWS.md",
    "funding-uri" => "https://github.com/scenic-views/scenic"
  }

  spec.add_development_dependency "bundler", ">= 1.5"
  spec.add_development_dependency "database_cleaner"
  spec.add_development_dependency "rake"
  spec.add_development_dependency "rspec", ">= 3.3"
  spec.add_development_dependency "pg"
  spec.add_development_dependency "pry"
  spec.add_development_dependency "ammeter", ">= 1.1.3"
  spec.add_development_dependency "yard"
  spec.add_development_dependency "redcarpet"
  spec.add_development_dependency "standard"

  spec.add_dependency "activerecord", ">= 8.1.0"
  spec.add_dependency "activesupport", ">= 8.1.0"
  spec.add_dependency "railties", ">= 8.1.0"

  spec.required_ruby_version = ">= 3.2.0"
end
