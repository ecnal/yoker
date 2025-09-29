# frozen_string_literal: true

module Yoker
  module Generators
    module VersionManager
      class Mise
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_mise_toml
          generate_mise_local if local_overrides_needed?
        end

        private

        def generate_mise_toml
          tools = base_tools

          # Add additional tools based on configuration
          tools.merge!(additional_tools)

          shell.template(
            "version_managers/mise.toml.erb",
            "mise.toml",
            {
              tools: tools,
              tasks: mise_tasks,
              settings: mise_settings
            }
          )
        end

        def generate_mise_local
          shell.template(
            "version_managers/mise.local.toml.erb",
            ".mise.local.toml",
            {
              local_overrides: local_overrides
            }
          )
        end

        def base_tools
          {
            "ruby" => config[:ruby_version],
            "node" => "20.0.0" # Default Node version
          }
        end

        def additional_tools
          tools = {}

          if config[:container] == "none"
            case config[:database]
            when "postgresql"
              tools["postgres"] = "16"
            when "mysql"
              tools["mysql"] = "8.0"
            end
          end

          # Add Redis if it's in additional services
          tools["redis"] = "7.0" if config[:additional_services]&.include?("redis")

          tools
        end

        def mise_tasks
          {
            "dev:setup" => {
              "description" => "Set up development environment",
              "run" => "./bin/setup"
            },
            "dev:server" => {
              "description" => "Start development server",
              "run" => "bin/rails server"
            },
            "dev:console" => {
              "description" => "Start Rails console",
              "run" => "bin/rails console"
            },
            "test" => {
              "description" => "Run test suite",
              "run" => "bin/rails test"
            }
          }
        end

        def mise_settings
          {
            "experimental" => true,
            "activate_aggressive" => false,
            "legacy_version_file" => false
          }
        end

        def local_overrides_needed?
          # Generate local overrides for development-specific settings
          config[:container] != "none" || config[:additional_services]&.any?
        end

        def local_overrides
          overrides = {}

          if config[:container] != "none"
            overrides["env"] = {
              "DATABASE_URL" => database_url,
              "RAILS_ENV" => "development"
            }
          end

          if config[:additional_services]&.include?("redis")
            overrides["env"] ||= {}
            overrides["env"]["REDIS_URL"] = redis_url
          end

          overrides
        end

        def database_url
          case config[:database]
          when "postgresql"
            "postgresql://postgres:password@localhost:5432/#{config[:app_name]}_development"
          when "mysql"
            "mysql2://root:password@localhost:3306/#{config[:app_name]}_development"
          end
        end

        def redis_url
          "redis://localhost:6379/0"
        end
      end
    end
  end
end
