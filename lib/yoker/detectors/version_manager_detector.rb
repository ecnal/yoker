# frozen_string_literal: true

module Yoker
  module Detectors
    class VersionManagerDetector
      # Preference order for version managers
      PREFERENCE_ORDER = %w[mise rvm rbenv].freeze

      def self.detect
        # First, check which version managers are actually installed
        installed_managers = detect_installed_managers

        return "none" if installed_managers.empty?

        # Check for configuration files that match installed managers
        file_based_detection = detect_from_files

        # If we found a config file for an installed manager, use it
        return file_based_detection if file_based_detection && installed_managers.include?(file_based_detection)

        # Otherwise, return the highest priority installed manager
        PREFERENCE_ORDER.each do |manager|
          return manager if installed_managers.include?(manager)
        end

        "none"
      end

      def self.detect_installed_managers
        managers = []

        # Check for mise
        managers << "mise" if command_exists?("mise")

        # Check for rvm
        managers << "rvm" if command_exists?("rvm")

        # Check for rbenv
        managers << "rbenv" if command_exists?("rbenv")

        managers
      end

      def self.detect_from_files
        # Check for version manager configuration files
        return "mise" if File.exist?("mise.toml") || File.exist?(".mise.toml")
        return "mise" if File.exist?(".tool-versions") # mise/asdf format
        return "rvm" if File.exist?(".rvmrc") || File.exist?(".ruby-gemset")
        # .ruby-version alone suggests rbenv
        return "rbenv" if File.exist?(".ruby-version") && !File.exist?(".ruby-gemset")

        nil
      end

      def self.command_exists?(command)
        system("which #{command} > /dev/null 2>&1")
      end

      def self.current_ruby_version
        RUBY_VERSION
      end

      def self.ruby_version_from_file
        if File.exist?("mise.toml")
          extract_ruby_from_mise_toml
        elsif File.exist?(".ruby-version")
          File.read(".ruby-version").strip
        elsif File.exist?(".tool-versions")
          extract_ruby_from_tool_versions
        end
      end

      private

      def self.extract_ruby_from_mise_toml
        content = File.read("mise.toml")
        ::Regexp.last_match(1) if content =~ /ruby\s*=\s*["']([^"']+)["']/
      rescue StandardError
        nil
      end

      def self.extract_ruby_from_tool_versions
        content = File.read(".tool-versions")
        ruby_line = content.lines.find { |line| line.start_with?("ruby ") }
        ruby_line&.split&.last&.strip
      rescue StandardError
        nil
      end
    end
  end
end
