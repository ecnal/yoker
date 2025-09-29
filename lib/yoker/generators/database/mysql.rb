# frozen_string_literal: true

module Yoker
  module Generators
    module Database
      class Mysql
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_database_yml
          generate_init_sql if config[:container] != "none"
          generate_mysql_config if needs_custom_config?
        end

        private

        def generate_database_yml
          shell.template(
            "config/database_mysql.yml.erb",
            "config/database.yml",
            {
              app_name: config[:app_name],
              username: database_username,
              password: database_password,
              host: database_host,
              port: database_port,
              socket: database_socket,
              encoding: database_encoding
            }
          )
        end

        def generate_init_sql
          shell.template(
            "docker/init_mysql.sql.erb",
            "docker/init.sql",
            {
              app_name: config[:app_name],
              username: database_username,
              password: database_password,
              root_password: root_password
            }
          )
        end

        def generate_mysql_config
          shell.template(
            "config/mysql.cnf.erb",
            "config/mysql.cnf",
            mysql_config_options
          )
        end

        def database_username
          case config[:container]
          when "none"
            ENV["USER"] || "root"
          else
            "rails"
          end
        end

        def database_password
          case config[:container]
          when "none"
            # For native setup, often no password or user-specific
            ""
          else
            "password"
          end
        end

        def root_password
          config[:container] == "none" ? "" : "password"
        end

        def database_host
          case config[:container]
          when "none"
            "localhost"
          when "docker-compose"
            "db"
          else
            "localhost"
          end
        end

        def database_port
          3306
        end

        def database_socket
          # MySQL socket path varies by system
          case config[:container]
          when "none"
            detect_mysql_socket
          else
            nil # Not needed for containerized setup
          end
        end

        def database_encoding
          "utf8mb4"
        end

        def detect_mysql_socket
          possible_sockets = [
            "/tmp/mysql.sock",                    # macOS default
            "/var/run/mysqld/mysqld.sock",        # Ubuntu default
            "/var/lib/mysql/mysql.sock",          # CentOS/RHEL
            "/opt/homebrew/var/mysql/mysql.sock", # Homebrew on Apple Silicon
            "/usr/local/var/mysql/mysql.sock"     # Homebrew on Intel
          ]

          possible_sockets.find { |socket| File.exist?(socket) }
        end

        def mysql_config_options
          {
            max_connections: 200,
            innodb_buffer_pool_size: "256M",
            innodb_log_file_size: "64M",
            query_cache_size: "32M",
            tmp_table_size: "64M",
            max_heap_table_size: "64M",
            slow_query_log: development_mode?,
            general_log: development_mode? && config[:verbose]
          }
        end

        def development_mode?
          true # Always true for development setup
        end

        def needs_custom_config?
          # Generate custom MySQL config for performance tuning in development
          config[:container] != "none" || config[:additional_services]&.any?
        end
      end
    end
  end
end
