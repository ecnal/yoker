# frozen_string_literal: true

require "thor"
require "tty-prompt"
require "tty-spinner"
require "pastel"
require "fileutils"

module Yoker
  module CLI
    class Base < Thor
      include Thor::Actions

      def self.source_root
        Yoker.template_path
      end

      def template(source, destination, context = {})
        # Read the template file
        template_path = File.join(self.class.source_root, source)

        unless File.exist?(template_path)
          error "Template not found: #{template_path}"
          return
        end

        # Create the binding with the context
        template_content = File.read(template_path)

        # Use ERB to render the template
        require "erb"
        require "ostruct"

        # Convert hash to OpenStruct for easier access in templates
        binding_context = context.is_a?(Hash) ? OpenStruct.new(context) : context
        rendered = ERB.new(template_content, trim_mode: "-").result(binding_context.instance_eval { binding })

        # Write the file
        create_file(destination, rendered, force: true)
      end

      def create_file(path, content, options = {})
        return if File.exist?(path) && !options[:force] && !prompt.yes?("File #{path} exists. Overwrite?")

        # Create directory if it doesn't exist
        dir = File.dirname(path)
        FileUtils.mkdir_p(dir) unless Dir.exist?(dir)

        # Write the file
        File.write(path, content)
        success "Created #{path}"
      end

      def append_to_file(path, content)
        File.open(path, "a") { |f| f.write(content) }
        info "Updated #{path}"
      end

      private

      def prompt
        @prompt ||= TTY::Prompt.new
      end

      def pastel
        @pastel ||= Pastel.new
      end

      def success(message)
        puts pastel.green("✅ #{message}")
      end

      def info(message)
        puts pastel.blue("ℹ️  #{message}")
      end

      def warning(message)
        puts pastel.yellow("⚠️  #{message}")
      end

      def error(message)
        puts pastel.red("❌ #{message}")
      end

      def spinner(message)
        TTY::Spinner.new("[:spinner] #{message}", format: :dots)
      end

      def detect_rails_app!
        return if Detectors::RailsDetector.rails_app?

        error "This doesn't appear to be a Rails application directory"
        error "Please run this command from the root of a Rails project"
        exit 1
      end

      def current_directory_name
        File.basename(Dir.pwd)
      end

      def sanitize_name(name)
        name.gsub(/[^a-zA-Z0-9]/, "_").downcase
      end
    end
  end
end
