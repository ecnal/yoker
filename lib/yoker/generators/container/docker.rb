# frozen_string_literal: true

module Yoker
  module Generators
    module Container
      class Docker
        attr_reader :config, :shell

        def initialize(config, shell)
          @config = config
          @shell = shell
        end

        def generate
          generate_dockerfile if should_generate_dockerfile?
          generate_dockerignore
          generate_docker_scripts
          generate_network_setup if needs_custom_network?
        end

        private

        def generate_dockerfile
          shell.template(
            "docker/Dockerfile.erb",
            "Dockerfile",
            dockerfile_context
          )
        end

        def generate_dockerignore
          shell.template(
            "docker/dockerignore.erb",
            ".dockerignore",
            {}
          )
        end

        def generate_docker_scripts
          # Generate convenience scripts for Docker management
          generate_docker_dev_script
          generate_docker_setup_script
        end

        def generate_docker_dev_script
          shell.template(
            "docker/dev.sh.erb",
            "bin/docker-dev",
            {
              app_name: config[:app_name],
              database: config[:database],
              additional_services: config[:additional_services] || []
            }
          )

          # Make executable
          File.chmod(0o755, "bin/docker-dev") if File.exist?("bin/docker-dev")
        end

        def generate_docker_setup_script
          shell.template(
            "docker/docker-setup.sh.erb",
            "bin/docker-setup",
            docker_setup_context
          )

          # Make executable
          File.chmod(0o755, "bin/docker-setup") if File.exist?("bin/docker-setup")
        end

        def generate_network_setup
          # Create a custom Docker network for service communication
          network_name = "#{config[:app_name]}_network"

          shell.create_file(
            "docker/network-setup.sh",
            network_setup_script(network_name)
          )

          File.chmod(0o755, "docker/network-setup.sh") if File.exist?("docker/network-setup.sh")
        end

        def dockerfile_context
          {
            ruby_version: config[:ruby_version],
            database: config[:database],
            version_manager: config[:version_manager],
            additional_packages: dockerfile_packages,
            app_name: config[:app_name],
            additional_services: config[:additional_services] || [],
            needs_custom_entrypoint?: false # Standalone Docker doesn't need complex entrypoint
          }
        end

        def docker_setup_context
          {
            app_name: config[:app_name],
            database: config[:database],
            database_image: database_image,
            database_environment: database_environment,
            database_ports: database_ports,
            database_volumes: database_volumes,
            database_health_check: database_health_check,
            additional_containers: additional_containers,
            network_name: "#{config[:app_name]}_network"
          }
        end

        def dockerfile_packages
          packages = %w[build-base git bash curl tzdata ca-certificates]

          case config[:database]
          when "postgresql"
            packages << "postgresql-dev" << "postgresql-client"
          when "mysql"
            packages << "mysql-dev" << "mysql-client"
          end

          # Add Node.js if needed for assets
          packages << "nodejs" << "npm"

          packages
        end

        def database_image
          case config[:database]
          when "postgresql"
            "postgres:18-alpine"
          when "mysql"
            "mysql:8.0"
          when "sqlite3"
            nil # SQLite doesn't need a container
          end
        end

        def database_environment
          case config[:database]
          when "postgresql"
            {
              "POSTGRES_DB" => "#{config[:app_name]}_development",
              "POSTGRES_USER" => "postgres",
              "POSTGRES_PASSWORD" => "password"
            }
          when "mysql"
            {
              "MYSQL_ROOT_PASSWORD" => "password",
              "MYSQL_DATABASE" => "#{config[:app_name]}_development",
              "MYSQL_USER" => "rails",
              "MYSQL_PASSWORD" => "password"
            }
          else
            {}
          end
        end

        def database_ports
          case config[:database]
          when "postgresql"
            "5432:5432"
          when "mysql"
            "3306:3306"
          else
            nil
          end
        end

        def database_volumes
          container_name = "#{config[:app_name]}_#{config[:database]}"

          case config[:database]
          when "postgresql"
            [
              "#{container_name}_data:/var/lib/postgresql/data",
              "./docker/init.sql:/docker-entrypoint-initdb.d/init.sql:ro"
            ]
          when "mysql"
            [
              "#{container_name}_data:/var/lib/mysql"
            ]
          else
            []
          end
        end

        def database_health_check
          case config[:database]
          when "postgresql"
            "pg_isready -U postgres"
          when "mysql"
            "mysqladmin ping -h localhost -u root -ppassword"
          else
            nil
          end
        end

        def additional_containers
          containers = []

          if config[:additional_services]&.include?("redis")
            containers << {
              name: "#{config[:app_name]}_redis",
              image: "redis:7-alpine",
              ports: "6379:6379",
              volumes: ["#{config[:app_name]}_redis_data:/data"]
            }
          end

          if config[:additional_services]&.include?("mailcatcher")
            containers << {
              name: "#{config[:app_name]}_mailcatcher",
              image: "schickling/mailcatcher",
              ports: "1080:1080 -p 1025:1025"
            }
          end

          containers
        end

        def network_setup_script(network_name)
          <<~BASH
            #!/bin/bash
            # Docker network setup for #{config[:app_name]}
            # Generated by rails-dev-setup

            set -e

            NETWORK_NAME="#{network_name}"

            echo "Setting up Docker network: $NETWORK_NAME"

            # Create network if it doesn't exist
            if ! docker network ls | grep -q "$NETWORK_NAME"; then
              echo "Creating Docker network: $NETWORK_NAME"
              docker network create "$NETWORK_NAME"
            else
              echo "Docker network $NETWORK_NAME already exists"
            fi

            echo "✅ Network setup complete"
          BASH
        end

        def should_generate_dockerfile?
          # Generate Dockerfile unless it already exists and user doesn't want to overwrite
          !File.exist?("Dockerfile") || config[:force_overwrite]
        end

        def needs_custom_network?
          # Custom network needed when we have multiple services
          config[:additional_services]&.any? || config[:database] != "sqlite3"
        end
      end
    end
  end
end
