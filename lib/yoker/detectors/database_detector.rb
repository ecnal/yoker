# frozen_string_literal: true

module Yoker
  module Detectors
    class DatabaseDetector
      def self.detect
        return "postgresql" if gemfile_includes?("pg")
        return "mysql" if gemfile_includes?("mysql2")
        return "sqlite3" if gemfile_includes?("sqlite3")

        # Check database.yml
        detect_from_database_yml
      end

      private

      def self.gemfile_includes?(gem_name)
        return false unless File.exist?("Gemfile")

        File.read("Gemfile").include?(gem_name)
      end

      def self.detect_from_database_yml
        return nil unless File.exist?("config/database.yml")

        db_config = File.read("config/database.yml")
        return "postgresql" if db_config.include?("postgresql") || db_config.include?("adapter: postgresql")
        return "mysql" if db_config.include?("mysql") || db_config.include?("adapter: mysql2")
        return "sqlite3" if db_config.include?("sqlite") || db_config.include?("adapter: sqlite3")

        nil
      end
    end
  end
end
