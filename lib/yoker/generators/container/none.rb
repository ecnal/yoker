# frozen_string_literal: true

module Yoker
  module Generators
    module Container
      class None
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_native_setup_instructions
          generate_database_setup_scripts if needs_database_setup?
          generate_service_setup_scripts if needs_service_setup?
          create_development_procfile if needs_procfile?
        end

        private

        def generate_native_setup_instructions
          shell.template(
            "native/SETUP_INSTRUCTIONS.md.erb",
            "SETUP_INSTRUCTIONS.md",
            {
              app_name: config[:app_name],
              database: config[:database],
              version_manager: config[:version_manager],
              ruby_version: config[:ruby_version],
              additional_services: config[:additional_services] || [],
              installation_commands: installation_commands,
              service_commands: service_commands
            }
          )
        end

        def generate_database_setup_scripts
          case config[:database]
          when "postgresql"
            generate_postgresql_setup
          when "mysql"
            generate_mysql_setup
          end
        end

        def generate_postgresql_setup
          shell.template(
            "native/postgresql-setup.sh.erb",
            "bin/postgresql-setup",
            {
              app_name: config[:app_name],
              version_manager: config[:version_manager]
            }
          )

          File.chmod(0o755, "bin/postgresql-setup") if File.exist?("bin/postgresql-setup")
        end

        def generate_mysql_setup
          shell.template(
            "native/mysql-setup.sh.erb",
            "bin/mysql-setup",
            {
              app_name: config[:app_name],
              version_manager: config[:version_manager]
            }
          )

          File.chmod(0o755, "bin/mysql-setup") if File.exist?("bin/mysql-setup")
        end

        def generate_service_setup_scripts
          generate_redis_setup if config[:additional_services]&.include?("redis")

          return unless config[:additional_services]&.include?("sidekiq")

          generate_sidekiq_setup
        end

        def generate_redis_setup
          shell.template(
            "native/redis-setup.sh.erb",
            "bin/redis-setup",
            {
              version_manager: config[:version_manager]
            }
          )

          File.chmod(0o755, "bin/redis-setup") if File.exist?("bin/redis-setup")
        end

        def generate_sidekiq_setup
          shell.template(
            "native/sidekiq.yml.erb",
            "config/sidekiq.yml",
            {
              app_name: config[:app_name]
            }
          )
        end

        def create_development_procfile
          services = ["web: bundle exec rails server -b 0.0.0.0 -p 3000"]

          services << "sidekiq: bundle exec sidekiq" if config[:additional_services]&.include?("sidekiq")

          shell.create_file("Procfile.dev", services.join("\n"))
        end

        def installation_commands
          {
            "homebrew_packages" => homebrew_packages,
            "apt_packages" => apt_packages,
            "database_commands" => database_installation_commands,
            "service_commands" => service_installation_commands
          }
        end

        def homebrew_packages
          packages = []

          case config[:database]
          when "postgresql"
            packages << "postgresql@16"
          when "mysql"
            packages << "mysql@8.0"
          end

          packages << "redis" if config[:additional_services]&.include?("redis")

          packages
        end

        def apt_packages
          packages = []

          case config[:database]
          when "postgresql"
            packages << "postgresql" << "postgresql-contrib" << "libpq-dev"
          when "mysql"
            packages << "mysql-server" << "libmysqlclient-dev"
          end

          packages << "redis-server" if config[:additional_services]&.include?("redis")

          packages
        end

        def database_installation_commands
          commands = {}

          case config[:database]
          when "postgresql"
            commands["macos"] = [
              "brew install postgresql@16",
              "brew services start postgresql@16",
              "createdb #{config[:app_name]}_development",
              "createdb #{config[:app_name]}_test"
            ]
            commands["ubuntu"] = [
              "sudo apt update",
              "sudo apt install -y postgresql postgresql-contrib libpq-dev",
              "sudo systemctl start postgresql",
              "sudo systemctl enable postgresql",
              "sudo -u postgres createuser -s $USER",
              "createdb #{config[:app_name]}_development",
              "createdb #{config[:app_name]}_test"
            ]
          when "mysql"
            commands["macos"] = [
              "brew install mysql@8.0",
              "brew services start mysql@8.0",
              "mysql -u root -e \"CREATE DATABASE #{config[:app_name]}_development;\"",
              "mysql -u root -e \"CREATE DATABASE #{config[:app_name]}_test;\""
            ]
            commands["ubuntu"] = [
              "sudo apt update",
              "sudo apt install -y mysql-server libmysqlclient-dev",
              "sudo systemctl start mysql",
              "sudo systemctl enable mysql",
              "sudo mysql -e \"CREATE DATABASE #{config[:app_name]}_development;\"",
              "sudo mysql -e \"CREATE DATABASE #{config[:app_name]}_test;\""
            ]
          end

          commands
        end

        def service_installation_commands
          commands = {}

          if config[:additional_services]&.include?("redis")
            commands["redis"] = {
              "macos" => [
                "brew install redis",
                "brew services start redis"
              ],
              "ubuntu" => [
                "sudo apt install -y redis-server",
                "sudo systemctl start redis-server",
                "sudo systemctl enable redis-server"
              ]
            }
          end

          commands
        end

        def service_commands
          commands = {}

          case config[:database]
          when "postgresql"
            commands["postgresql"] = {
              "start" => service_start_command("postgresql"),
              "stop" => service_stop_command("postgresql"),
              "status" => service_status_command("postgresql")
            }
          when "mysql"
            commands["mysql"] = {
              "start" => service_start_command("mysql"),
              "stop" => service_stop_command("mysql"),
              "status" => service_status_command("mysql")
            }
          end

          if config[:additional_services]&.include?("redis")
            commands["redis"] = {
              "start" => service_start_command("redis"),
              "stop" => service_stop_command("redis"),
              "status" => service_status_command("redis")
            }
          end

          commands
        end

        def service_start_command(service)
          case service
          when "postgresql"
            {
              "macos" => "brew services start postgresql@16",
              "ubuntu" => "sudo systemctl start postgresql"
            }
          when "mysql"
            {
              "macos" => "brew services start mysql@8.0",
              "ubuntu" => "sudo systemctl start mysql"
            }
          when "redis"
            {
              "macos" => "brew services start redis",
              "ubuntu" => "sudo systemctl start redis-server"
            }
          end
        end

        def service_stop_command(service)
          case service
          when "postgresql"
            {
              "macos" => "brew services stop postgresql@16",
              "ubuntu" => "sudo systemctl stop postgresql"
            }
          when "mysql"
            {
              "macos" => "brew services stop mysql@8.0",
              "ubuntu" => "sudo systemctl stop mysql"
            }
          when "redis"
            {
              "macos" => "brew services stop redis",
              "ubuntu" => "sudo systemctl stop redis-server"
            }
          end
        end

        def service_status_command(service)
          case service
          when "postgresql"
            {
              "macos" => "brew services list | grep postgresql",
              "ubuntu" => "sudo systemctl status postgresql"
            }
          when "mysql"
            {
              "macos" => "brew services list | grep mysql",
              "ubuntu" => "sudo systemctl status mysql"
            }
          when "redis"
            {
              "macos" => "brew services list | grep redis",
              "ubuntu" => "sudo systemctl status redis-server"
            }
          end
        end

        def needs_database_setup?
          config[:database] != "sqlite3"
        end

        def needs_service_setup?
          config[:additional_services]&.any?
        end

        def needs_procfile?
          config[:additional_services]&.include?("sidekiq") || config[:database] != "sqlite3"
        end
      end
    end
  end
end
