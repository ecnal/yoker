# frozen_string_literal: true

require "yaml"
require "toml-rb" if defined?(TomlRB)

module Yoker
  class Configuration
    SUPPORTED_DATABASES = %w[postgresql mysql sqlite3].freeze
    SUPPORTED_VERSION_MANAGERS = %w[mise rbenv rvm none].freeze
    SUPPORTED_CONTAINERS = %w[docker-compose docker none].freeze
    SUPPORTED_ADDITIONAL_SERVICES = %w[redis sidekiq mailcatcher].freeze

    DEFAULT_RUBY_VERSION = RUBY_VERSION
    DEFAULT_DATABASE = "postgresql"
    DEFAULT_VERSION_MANAGER = "mise"
    DEFAULT_CONTAINER = "docker-compose"

    attr_accessor :app_name, :ruby_version, :database, :version_manager,
                  :container, :additional_services, :force_overwrite,
                  :backup_existing, :verbose, :database_port, :database_username,
                  :database_password, :database_host

    def initialize(options = {})
      @app_name = options[:app_name] || detect_app_name
      @ruby_version = options[:ruby_version] || DEFAULT_RUBY_VERSION
      @database = options[:database] || DEFAULT_DATABASE
      @version_manager = options[:version_manager] || DEFAULT_VERSION_MANAGER
      @container = options[:container] || DEFAULT_CONTAINER
      @additional_services = Array(options[:additional_services])
      @force_overwrite = options[:force_overwrite] || false
      @backup_existing = options[:backup_existing] || true
      @verbose = options[:verbose] || false

      # Database-specific settings
      @database_port = options[:database_port] || default_database_port
      @database_username = options[:database_username] || default_database_username
      @database_password = options[:database_password] || default_database_password
      @database_host = options[:database_host] || default_database_host

      validate!
    end

    def to_h
      {
        app_name: app_name,
        ruby_version: ruby_version,
        database: database,
        version_manager: version_manager,
        container: container,
        additional_services: additional_services,
        force_overwrite: force_overwrite,
        backup_existing: backup_existing,
        verbose: verbose,
        database_port: database_port,
        database_username: database_username,
        database_password: database_password,
        database_host: database_host
      }
    end

    def self.from_file(path)
      return new unless File.exist?(path)

      case File.extname(path)
      when ".yml", ".yaml"
        from_yaml(path)
      when ".toml"
        from_toml(path)
      else
        raise InvalidConfigurationError, "Unsupported configuration file format: #{path}"
      end
    end

    def self.from_yaml(path)
      config = YAML.safe_load(File.read(path), symbolize_names: true)
      new(config)
    rescue StandardError => e
      raise InvalidConfigurationError, "Failed to load YAML configuration: #{e.message}"
    end

    def self.from_toml(path)
      raise InvalidConfigurationError, "toml-rb gem required to load TOML configuration" unless defined?(TomlRB)

      config = TomlRB.load_file(path)
      symbolized_config = deep_symbolize_keys(config)
      new(symbolized_config)
    rescue StandardError => e
      raise InvalidConfigurationError, "Failed to load TOML configuration: #{e.message}"
    end

    def save_to_file(path)
      case File.extname(path)
      when ".yml", ".yaml"
        File.write(path, to_h.to_yaml)
      when ".toml"
        raise InvalidConfigurationError, "toml-rb gem required to save TOML configuration" unless defined?(TomlRB)

        File.write(path, TomlRB.dump(to_h.stringify_keys))
      else
        raise InvalidConfigurationError, "Unsupported configuration file format: #{path}"
      end
    end

    # Validation methods
    def valid?
      validate!
      true
    rescue InvalidConfigurationError
      false
    end

    def postgresql?
      database == "postgresql"
    end

    def mysql?
      database == "mysql"
    end

    def sqlite?
      database == "sqlite3"
    end

    def uses_containers?
      container != "none"
    end

    def uses_docker_compose?
      container == "docker-compose"
    end

    def uses_version_manager?
      version_manager != "none"
    end

    def uses_mise?
      version_manager == "mise"
    end

    def includes_service?(service)
      additional_services.include?(service.to_s)
    end

    def database_service_needed?
      uses_containers? && !sqlite?
    end

    def redis_needed?
      includes_service?("redis") || includes_service?("sidekiq")
    end

    # Merge configurations (for updating existing configs)
    def merge!(other_config)
      return self unless other_config.is_a?(Configuration)

      other_config.to_h.each do |key, value|
        public_send("#{key}=", value) if respond_to?("#{key}=") && !value.nil?
      end

      validate!
      self
    end

    private

    def validate!
      validate_database!
      validate_version_manager!
      validate_container!
      validate_additional_services!
      validate_ruby_version!
      validate_app_name!
      validate_compatibility!
    end

    def validate_database!
      return if SUPPORTED_DATABASES.include?(database)

      raise UnsupportedDatabaseError, database
    end

    def validate_version_manager!
      return if SUPPORTED_VERSION_MANAGERS.include?(version_manager)

      raise UnsupportedVersionManagerError, version_manager
    end

    def validate_container!
      return if SUPPORTED_CONTAINERS.include?(container)

      raise UnsupportedContainerError, container
    end

    def validate_additional_services!
      invalid_services = additional_services - SUPPORTED_ADDITIONAL_SERVICES
      unless invalid_services.empty?
        raise InvalidConfigurationError,
              "Unsupported additional services: #{invalid_services.join(", ")}"
      end

      # Validate service dependencies
      return unless includes_service?("sidekiq") && !includes_service?("redis")

      raise ConfigurationConflictError,
            "Sidekiq requires Redis. Please include 'redis' in additional_services"
    end

    def validate_ruby_version!
      return if ruby_version.match?(/\A\d+\.\d+(\.\d+)?\z/)

      raise InvalidConfigurationError,
            "Invalid Ruby version format: #{ruby_version}. Expected format: X.Y.Z"
    end

    def validate_app_name!
      raise InvalidConfigurationError, "App name cannot be empty" if app_name.nil? || app_name.empty?

      return if app_name.match?(/\A[a-zA-Z0-9_-]+\z/)

      raise InvalidConfigurationError,
            "App name contains invalid characters. Only alphanumeric, underscore, and hyphen allowed"
    end

    def validate_compatibility!
      # SQLite doesn't need containers for database
      if sqlite? && uses_containers?
        # This is allowed but warn that database container won't be created
      end

      # Some services only make sense with containers
      if !uses_containers? && includes_service?("mailcatcher")
        raise ConfigurationConflictError,
              "Mailcatcher service requires containerization (Docker or Docker Compose)"
      end

      # Version manager compatibility
      nil unless version_manager == "mise" && !uses_containers?
      # Mise can manage database tools natively
    end

    def detect_app_name
      if File.exist?("config/application.rb")
        # Try to extract from Rails application.rb
        content = File.read("config/application.rb")
        return ::Regexp.last_match(1).downcase if content =~ /module\s+(\w+)/
      end

      # Fallback to directory name
      File.basename(Dir.pwd).gsub(/[^a-zA-Z0-9]/, "_").downcase
    end

    def default_database_port
      case database
      when "postgresql" then 5432
      when "mysql" then 3306
      when "sqlite3" then nil
      end
    end

    def default_database_username
      case database
      when "postgresql"
        uses_containers? ? "postgres" : ENV["USER"] || "postgres"
      when "mysql"
        uses_containers? ? "rails" : "root"
      when "sqlite3" then nil
      end
    end

    def default_database_password
      case database
      when "postgresql", "mysql"
        uses_containers? ? "password" : ""
      when "sqlite3" then nil
      end
    end

    def default_database_host
      uses_containers? ? "db" : "localhost"
    end

    def self.deep_symbolize_keys(hash)
      hash.each_with_object({}) do |(key, value), result|
        new_key = key.to_sym
        new_value = value.is_a?(Hash) ? deep_symbolize_keys(value) : value
        result[new_key] = new_value
      end
    end
  end
end
