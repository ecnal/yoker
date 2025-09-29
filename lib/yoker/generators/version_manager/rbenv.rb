# frozen_string_literal: true

module Yoker
  module Generators
    module VersionManager
      class Rbenv
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_ruby_version_file
          generate_gemrc if needs_gemrc?
          generate_rbenv_vars if needs_env_vars?
          create_rbenv_setup_script
        end

        private

        def generate_ruby_version_file
          shell.create_file(
            ".ruby-version",
            "#{config[:ruby_version]}\n"
          )
        end

        def generate_gemrc
          shell.template(
            "version_managers/gemrc.erb",
            ".gemrc",
            {
              development_mode: true,
              skip_rdoc: true,
              skip_ri: true,
              parallel_install: true,
              verbose: config[:verbose]
            }
          )
        end

        def generate_rbenv_vars
          env_vars = build_environment_variables

          return unless env_vars.any?

          shell.create_file(
            ".rbenv-vars",
            env_vars.map { |key, value| "#{key}=#{value}" }.join("\n") + "\n"
          )
        end

        def create_rbenv_setup_script
          shell.template(
            "version_managers/rbenv_setup.sh.erb",
            "bin/rbenv-setup",
            {
              ruby_version: config[:ruby_version],
              app_name: config[:app_name],
              bundler_version: detect_bundler_version,
              gems_to_install: development_gems
            }
          )

          File.chmod(0o755, "bin/rbenv-setup") if File.exist?("bin/rbenv-setup")
        end

        def build_environment_variables
          vars = {}

          # Database configuration
          vars["DATABASE_URL"] = database_url if config[:container] != "none" && config[:database] != "sqlite3"

          # Redis configuration
          if config[:additional_services]&.include?("redis")
            redis_host = config[:container] == "docker-compose" ? "redis" : "localhost"
            vars["REDIS_URL"] = "redis://#{redis_host}:6379/0"
          end

          # Rails environment
          vars["RAILS_ENV"] = "development"

          # Performance settings
          vars["RUBY_GC_HEAP_INIT_SLOTS"] = "10000"
          vars["RUBY_GC_HEAP_FREE_SLOTS"] = "4000"
          vars["RUBY_GC_HEAP_GROWTH_FACTOR"] = "1.1"
          vars["RUBY_GC_HEAP_GROWTH_MAX_SLOTS"] = "10000"

          # Development-specific settings
          vars["BUNDLE_JOBS"] = "4"
          vars["BUNDLE_RETRY"] = "3"

          # Editor configuration
          vars["EDITOR"] = detect_editor
          vars["VISUAL"] = detect_editor

          vars.compact
        end

        def database_url
          case config[:database]
          when "postgresql"
            host = config[:container] == "docker-compose" ? "db" : "localhost"
            "postgresql://postgres:password@#{host}:5432/#{config[:app_name]}_development"
          when "mysql"
            host = config[:container] == "docker-compose" ? "db" : "localhost"
            "mysql2://rails:password@#{host}:3306/#{config[:app_name]}_development"
          end
        end

        def detect_bundler_version
          # Try to detect current bundler version, fallback to latest
          bundler_version = `bundle --version 2>/dev/null`.match(/\d+\.\d+\.\d+/)&.[](0)
          bundler_version || "latest"
        rescue StandardError
          "latest"
        end

        def development_gems
          gems = []

          # Always useful development gems
          gems << { name: "debug", version: "~> 1.8" }
          gems << { name: "pry", version: "~> 0.14" }
          gems << { name: "pry-rails", version: "~> 0.3" }

          # Database-specific gems
          case config[:database]
          when "postgresql"
            gems << { name: "pg", version: "~> 1.5" }
          when "mysql"
            gems << { name: "mysql2", version: "~> 0.5" }
          when "sqlite3"
            gems << { name: "sqlite3", version: "~> 1.6" }
          end

          # Additional service gems
          gems << { name: "redis", version: "~> 5.0" } if config[:additional_services]&.include?("redis")

          gems << { name: "sidekiq", version: "~> 7.0" } if config[:additional_services]&.include?("sidekiq")

          gems
        end

        def detect_editor
          editors = %w[code subl atom vim nano]
          detected = editors.find { |editor| system("which #{editor} > /dev/null 2>&1") }
          detected || "vim"
        end

        def needs_gemrc?
          # Always generate .gemrc for better gem installation experience
          true
        end

        def needs_env_vars?
          # Generate .rbenv-vars if we have containerized services or specific config
          config[:container] != "none" || config[:additional_services]&.any?
        end
      end
    end
  end
end
