# frozen_string_literal: true

module Yoker
  module Generators
    module Database
      class Postgresql
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_database_yml
          generate_init_sql if config[:container] != "none"
        end

        private

        def generate_database_yml
          shell.template(
            "config/database_postgresql.yml.erb",
            "config/database.yml",
            {
              app_name: config[:app_name],
              username: database_username,
              password: database_password,
              host: database_host,
              port: database_port
            }
          )
        end

        def generate_init_sql
          shell.template(
            "docker/init_postgresql.sql.erb",
            "docker/init.sql",
            {
              app_name: config[:app_name],
              username: database_username
            }
          )
        end

        def database_username
          config[:container] == "none" ? ENV["USER"] || "postgres" : "postgres"
        end

        def database_password
          config[:container] == "none" ? "" : "password"
        end

        def database_host
          config[:container] == "none" ? "localhost" : "db"
        end

        def database_port
          5432
        end
      end
    end
  end
end
