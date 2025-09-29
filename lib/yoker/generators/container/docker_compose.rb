# frozen_string_literal: true

module Yoker
  module Generators
    module Container
      class DockerCompose
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_compose_file
          generate_dockerfile
          generate_dockerignore
          generate_entrypoint if needs_custom_entrypoint?
        end

        private

        def generate_compose_file
          services = base_services
          services.merge!(additional_services)

          shell.template(
            "docker/docker-compose.yml.erb",
            "docker-compose.yml",
            {
              services: services,
              volumes: compose_volumes,
              networks: compose_networks
            }
          )
        end

        def generate_dockerfile
          shell.template(
            "docker/Dockerfile.erb",
            "Dockerfile",
            {
              ruby_version: config[:ruby_version],
              database: config[:database],
              version_manager: config[:version_manager],
              additional_packages: dockerfile_packages
            }
          )
        end

        def generate_dockerignore
          shell.template(
            "docker/dockerignore.erb",
            ".dockerignore",
            {}
          )
        end

        def generate_entrypoint
          shell.template(
            "docker/entrypoint.sh.erb",
            "docker/entrypoint.sh",
            config
          )

          File.chmod(0o755, "docker/entrypoint.sh") if File.exist?("docker/entrypoint.sh")
        end

        def base_services
          services = {}

          # Database service
          services[:db] = database_service_config

          # Web service
          services[:web] = web_service_config

          services
        end

        def database_service_config
          case config[:database]
          when "postgresql"
            {
              image: "postgres:18-alpine",
              environment: {
                "POSTGRES_DB" => "#{config[:app_name]}_development",
                "POSTGRES_USER" => "postgres",
                "POSTGRES_PASSWORD" => "password"
              },
              ports: ["5432:5432"],
              volumes: [
                "postgres_data:/var/lib/postgresql/data",
                "./docker/init.sql:/docker-entrypoint-initdb.d/init.sql:ro"
              ],
              healthcheck: {
                test: ["CMD-SHELL", "pg_isready -U postgres"],
                interval: "10s",
                timeout: "5s",
                retries: 5
              }
            }
          when "mysql"
            {
              image: "mysql:8.0",
              environment: {
                "MYSQL_ROOT_PASSWORD" => "password",
                "MYSQL_DATABASE" => "#{config[:app_name]}_development",
                "MYSQL_USER" => "rails",
                "MYSQL_PASSWORD" => "password"
              },
              ports: ["3306:3306"],
              volumes: [
                "mysql_data:/var/lib/mysql"
              ],
              healthcheck: {
                test: ["CMD", "mysqladmin", "ping", "-h", "localhost"],
                interval: "10s",
                timeout: "5s",
                retries: 5
              }
            }
          end
        end

        def web_service_config
          depends_on = { db: { condition: "service_healthy" } }

          # Add Redis dependency if included
          depends_on[:redis] = { condition: "service_started" } if config[:additional_services]&.include?("redis")

          {
            build: ".",
            command: 'bash -c "rm -f tmp/pids/server.pid && bundle exec rails s -b \'0.0.0.0\'"',
            volumes: [
              ".:/rails",
              "gem_cache:/usr/local/bundle"
            ],
            ports: ["3000:3000"],
            depends_on: depends_on,
            environment: web_environment,
            stdin_open: true,
            tty: true
          }
        end

        def additional_services
          services = {}

          # Redis service
          if config[:additional_services]&.include?("redis")
            services[:redis] = {
              image: "redis:7-alpine",
              ports: ["6379:6379"],
              volumes: ["redis_data:/data"]
            }
          end

          # Sidekiq service
          if config[:additional_services]&.include?("sidekiq")
            services[:sidekiq] = {
              build: ".",
              command: "bundle exec sidekiq",
              volumes: [
                ".:/rails",
                "gem_cache:/usr/local/bundle"
              ],
              depends_on: {
                db: { condition: "service_healthy" },
                redis: { condition: "service_started" }
              },
              environment: web_environment
            }
          end

          # Mailcatcher service
          if config[:additional_services]&.include?("mailcatcher")
            services[:mailcatcher] = {
              image: "schickling/mailcatcher",
              ports: ["1080:1080", "1025:1025"]
            }
          end

          services
        end

        def web_environment
          env = {
            "DATABASE_URL" => database_url,
            "RAILS_ENV" => "development"
          }

          env["REDIS_URL"] = "redis://redis:6379/0" if config[:additional_services]&.include?("redis")

          if config[:additional_services]&.include?("mailcatcher")
            env["SMTP_HOST"] = "mailcatcher"
            env["SMTP_PORT"] = "1025"
          end

          env
        end

        def database_url
          case config[:database]
          when "postgresql"
            "postgresql://postgres:password@db:5432/#{config[:app_name]}_development"
          when "mysql"
            "mysql2://rails:password@db:3306/#{config[:app_name]}_development"
          end
        end

        def compose_volumes
          volumes = ["gem_cache"]

          case config[:database]
          when "postgresql"
            volumes << "postgres_data"
          when "mysql"
            volumes << "mysql_data"
          end

          volumes << "redis_data" if config[:additional_services]&.include?("redis")

          volumes
        end

        def compose_networks
          {
            default: {
              driver: "bridge"
            }
          }
        end

        def dockerfile_packages
          packages = %w[build-base git bash curl tzdata]

          case config[:database]
          when "postgresql"
            packages << "postgresql-dev"
          when "mysql"
            packages << "mysql-dev"
          end

          packages << "nodejs" << "npm" # For asset pipeline
          packages
        end

        def needs_custom_entrypoint?
          config[:additional_services]&.any? || config[:database] != "sqlite3"
        end
      end
    end
  end
end
