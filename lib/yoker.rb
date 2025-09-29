# frozen_string_literal: true

require_relative "yoker/version"
require_relative "yoker/configuration"
require_relative "yoker/errors"
require_relative "yoker/detectors/rails_detector"
require_relative "yoker/detectors/database_detector"
require_relative "yoker/detectors/version_manager_detector"

module Yoker
  class Error < StandardError; end

  def self.root
    File.dirname __dir__
  end

  def self.template_path
    File.join(root, "lib", "yoker", "templates")
  end

  def self.configuration
    @configuration ||= Configuration.new
  end

  def self.configure
    yield(configuration) if block_given?
  end

  def self.reset_configuration!
    @configuration = nil
  end
end
