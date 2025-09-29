# frozen_string_literal: true

require_relative "database/postgresql"
require_relative "database/mysql"
require_relative "database/sqlite"
require_relative "version_manager/mise"
require_relative "version_manager/rbenv"
require_relative "container/docker_compose"
require_relative "container/docker"

module Yoker
  module Generators
    class BaseGenerator
      attr_reader :config, :shell

      def initialize(config, shell)
        @config = config
        @shell = shell
      end

      def generate_all
        generate_version_manager_files
        generate_database_files
        generate_container_files
        generate_setup_script
        update_gemfile if config[:database] != "sqlite3"
      end

      private

      def generate_version_manager_files
        case config[:version_manager]
        when "mise"
          VersionManager::Mise.new(config, shell).generate
        when "rbenv"
          VersionManager::Rbenv.new(config, shell).generate
        end
      end

      def generate_database_files
        case config[:database]
        when "postgresql"
          Database::Postgresql.new(config, shell).generate
        when "mysql"
          Database::Mysql.new(config, shell).generate
        when "sqlite3"
          Database::Sqlite.new(config, shell).generate
        end
      end

      def generate_container_files
        case config[:container]
        when "docker-compose"
          Container::DockerCompose.new(config, shell).generate
        when "docker"
          Container::Docker.new(config, shell).generate
        when "none"
          Container::None.new(config, shell).generate
        end
      end

      def generate_setup_script
        shell.template(
          "bin/setup.rb.erb",
          "bin/setup",
          config
        )

        # Make executable
        File.chmod(0o755, "bin/setup") if File.exist?("bin/setup")
      end

      def update_gemfile
        gemfile_path = "Gemfile"
        return unless File.exist?(gemfile_path)

        gemfile_content = File.read(gemfile_path)

        # Add database gem if not present
        db_gem = database_gem_name
        unless gemfile_content.include?(db_gem)
          shell.append_to_file(gemfile_path, "\n# Database\ngem '#{db_gem}', '~> 1.1'\n")
        end

        # Add development gems
        dev_gems = development_gems
        dev_gems.each do |gem_name, version|
          next if gemfile_content.include?(gem_name)

          shell.append_to_file(
            gemfile_path,
            "\n# Development\ngem '#{gem_name}', '#{version}', group: :development\n"
          )
        end
      end

      def database_gem_name
        case config[:database]
        when "postgresql"
          "pg"
        when "mysql"
          "mysql2"
        when "sqlite3"
          "sqlite3"
        end
      end

      def development_gems
        {
          "debug" => "~> 1.8",
          "letter_opener" => "~> 1.8"
        }
      end
    end
  end
end
