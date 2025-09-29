# frozen_string_literal: true

require_relative "base"
require_relative "../generators/base_generator"

module Yoker
  module CLI
    class Init < Base
      desc "generate", "Generate development environment setup"

      option :database,
             type: :string,
             enum: %w[postgresql mysql sqlite3],
             desc: "Database adapter to use"

      option :version_manager,
             type: :string,
             enum: %w[mise rbenv rvm none],
             desc: "Ruby version manager to use"

      option :container,
             type: :string,
             enum: %w[docker-compose docker none],
             desc: "Containerization approach"

      option :ruby_version,
             type: :string,
             desc: "Ruby version to use"

      option :interactive,
             type: :boolean,
             default: false,
             aliases: %w[-i],
             desc: "Run in interactive mode"

      option :force,
             type: :boolean,
             default: false,
             aliases: %w[-f],
             desc: "Overwrite existing files"

      def generate
        detect_rails_app!

        info "Setting up development environment for Rails application: #{current_directory_name}"

        config = build_configuration

        info "Configuration:"
        display_configuration(config)

        return if !options[:force] && !prompt.yes?("Continue with this configuration?")

        spinner = spinner("Generating development setup files...")
        spinner.auto_spin

        begin
          generator = Generators::BaseGenerator.new(config, self)
          generator.generate_all

          spinner.success("✅ Development setup complete!")

          display_next_steps(config)
        rescue StandardError => e
          spinner.error("❌ Setup failed: #{e.message}")
          puts e.backtrace.join("\n") if ENV["DEBUG"]
          raise
        end
      end

      private

      def build_configuration
        config = {}

        config = if options[:interactive]
                   interactive_configuration
                 else
                   options_configuration
                 end

        # Fill in detected or default values
        config[:app_name] ||= sanitize_name(current_directory_name)
        config[:ruby_version] ||= RUBY_VERSION
        config[:database] ||= detect_database
        config[:version_manager] ||= detect_version_manager
        config[:container] ||= detect_container_preference

        config
      end

      def interactive_configuration
        config = {}

        config[:database] = prompt.select(
          "Which database would you like to use?",
          %w[postgresql mysql sqlite3],
          default: detect_database
        )

        config[:version_manager] = prompt.select(
          "Which Ruby version manager are you using?",
          %w[mise rbenv rvm none],
          default: detect_version_manager
        )

        config[:container] = prompt.select(
          "How would you like to handle containerization?",
          {
            "Docker Compose (recommended)" => "docker-compose",
            "Standalone Docker" => "docker",
            "No containers" => "none"
          }
        )

        config[:ruby_version] = prompt.ask(
          "Ruby version to use?",
          default: RUBY_VERSION
        )

        if config[:database] != "sqlite3"
          config[:additional_services] = prompt.multi_select(
            "Additional services to include?",
            %w[redis sidekiq mailcatcher],
            default: []
          )
        end

        config
      end

      def options_configuration
        {
          database: options[:database],
          version_manager: options[:version_manager],
          container: options[:container],
          ruby_version: options[:ruby_version]
        }.compact
      end

      def detect_database
        Detectors::DatabaseDetector.detect || "postgresql"
      end

      def detect_version_manager
        Detectors::VersionManagerDetector.detect || "mise"
      end

      def detect_container_preference
        return "docker-compose" if File.exist?("docker-compose.yml")
        return "docker" if File.exist?("Dockerfile")

        "docker-compose"
      end

      def display_configuration(config)
        puts ""
        puts pastel.cyan("  App name: ") + config[:app_name]
        puts pastel.cyan("  Database: ") + config[:database]
        puts pastel.cyan("  Ruby version: ") + config[:ruby_version]
        puts pastel.cyan("  Version manager: ") + config[:version_manager]
        puts pastel.cyan("  Containerization: ") + config[:container]

        if config[:additional_services]&.any?
          puts pastel.cyan("  Additional services: ") + config[:additional_services].join(", ")
        end
        puts ""
      end

      def display_next_steps(config)
        puts ""
        puts pastel.bright_green("🎉 Setup complete!")
        puts ""
        puts "Next steps:"
        puts "1. Review the generated files"
        puts "2. Run #{pastel.cyan("chmod +x bin/setup")} to make setup executable"
        puts "3. Run #{pastel.cyan("./bin/setup")} to initialize your development environment"

        if (config[:container] != "none") && (config[:container] == "docker-compose")
          puts "4. Use #{pastel.cyan("docker compose up -d")} to start services"
        end

        puts ""
        puts "Files generated:"
        puts "• bin/setup - Enhanced setup script"
        puts "• config/database.yml - Database configuration" if config[:database] != "sqlite3"
        puts "• docker-compose.yml - Container orchestration" if config[:container] == "docker-compose"
        puts "• Dockerfile - Container definition" if config[:container] != "none"
        puts "• mise.toml - Version manager configuration" if config[:version_manager] == "mise"
      end
    end
  end
end
