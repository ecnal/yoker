# frozen_string_literal: true

module Yoker
  module Detectors
    class RailsDetector
      def self.rails_app?
        File.exist?("config/application.rb") &&
          File.exist?("Gemfile") &&
          File.read("Gemfile").include?("rails")
      end

      def self.rails_version
        return nil unless rails_app?
        
        # Try to get version from Gemfile.lock first
        if File.exist?("Gemfile.lock")
          gemfile_lock = File.read("Gemfile.lock")
          # Look for the rails gem specifically in the GEM section
          # Format: "    rails (8.1.0.beta1)"
          if gemfile_lock =~ /^\s{4}rails\s+\(([^)]+)\)/
            return $1
          end
        end
        
        # Fallback to checking Rails constant if available
        begin
          require_relative File.expand_path("config/application", Dir.pwd)
          return Rails::VERSION::STRING if defined?(Rails::VERSION::STRING)
        rescue
          nil
        end
        
        nil
      rescue
        nil
      end

      def self.rails_api_only?
        return false unless rails_app?
        
        app_rb = File.read("config/application.rb")
        app_rb.include?("config.api_only = true")
      rescue
        false
      end
    end
  end
end
