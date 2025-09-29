# frozen_string_literal: true

module Yoker
  # Base error class for all Yoker errors
  class Error < StandardError; end

  # Raised when not in a Rails application directory
  class NotRailsAppError < Error
    def initialize(path = Dir.pwd)
      super("Directory '#{path}' is not a Rails application. Please run from Rails app root.")
    end
  end

  # Raised when required external tools are missing
  class MissingDependencyError < Error
    def initialize(tool, installation_hint = nil)
      message = "Required tool '#{tool}' is not installed or not in PATH."
      message += " #{installation_hint}" if installation_hint
      super(message)
    end
  end

  # Raised when Docker is not running or accessible
  class DockerNotAvailableError < MissingDependencyError
    def initialize
      super(
        "Docker",
        "Please ensure Docker is installed and running. Visit https://docs.docker.com/get-docker/"
      )
    end
  end

  # Raised when version manager is not available
  class VersionManagerNotAvailableError < MissingDependencyError
    def initialize(manager)
      hints = {
        "mise" => "Install with: curl https://mise.run | sh",
        "rbenv" => "Install with: brew install rbenv ruby-build",
        "rvm" => "Install with: \\curl -sSL https://get.rvm.io | bash"
      }

      super(manager, hints[manager])
    end
  end

  # Raised when configuration is invalid
  class InvalidConfigurationError < Error
    def initialize(message)
      super("Invalid configuration: #{message}")
    end
  end

  # Raised when unsupported database is specified
  class UnsupportedDatabaseError < InvalidConfigurationError
    def initialize(database)
      supported = %w[postgresql mysql sqlite3]
      super("Database '#{database}' is not supported. Supported: #{supported.join(", ")}")
    end
  end

  # Raised when unsupported version manager is specified
  class UnsupportedVersionManagerError < InvalidConfigurationError
    def initialize(manager)
      supported = %w[mise rbenv rvm none]
      super("Version manager '#{manager}' is not supported. Supported: #{supported.join(", ")}")
    end
  end

  # Raised when unsupported container option is specified
  class UnsupportedContainerError < InvalidConfigurationError
    def initialize(container)
      supported = %w[docker-compose docker none]
      super("Container option '#{container}' is not supported. Supported: #{supported.join(", ")}")
    end
  end

  # Raised when file operations fail
  class FileOperationError < Error
    def initialize(operation, path, reason = nil)
      message = "Failed to #{operation} '#{path}'"
      message += ": #{reason}" if reason
      super(message)
    end
  end

  # Raised when template is missing or invalid
  class TemplateError < Error
    def initialize(template_path, reason = nil)
      message = "Template error for '#{template_path}'"
      message += ": #{reason}" if reason
      super(message)
    end
  end

  # Raised when generator fails
  class GeneratorError < Error
    def initialize(generator_name, reason)
      super("Generator '#{generator_name}' failed: #{reason}")
    end
  end

  # Raised when service fails to start (Docker containers, etc.)
  class ServiceStartupError < Error
    def initialize(service_name, timeout = nil)
      message = "Service '#{service_name}' failed to start"
      message += " within #{timeout} seconds" if timeout
      super(message)
    end
  end

  # Raised when database operations fail
  class DatabaseError < Error
    def initialize(operation, database, reason = nil)
      message = "Database operation '#{operation}' failed for #{database}"
      message += ": #{reason}" if reason
      super(message)
    end
  end

  # Raised when Ruby version conflicts occur
  class RubyVersionError < Error
    def initialize(required, current)
      super("Ruby version mismatch. Required: #{required}, Current: #{current}")
    end
  end

  # Raised when conflicting configurations are detected
  class ConfigurationConflictError < InvalidConfigurationError
    def initialize(conflict_description)
      super("Configuration conflict: #{conflict_description}")
    end
  end

  # Raised when backup operations fail
  class BackupError < FileOperationError
    def initialize(path, reason = nil)
      super("backup", path, reason)
    end
  end

  # Raised when network operations fail (downloading, etc.)
  class NetworkError < Error
    def initialize(operation, reason = nil)
      message = "Network operation failed: #{operation}"
      message += " (#{reason})" if reason
      super(message)
    end
  end
end
