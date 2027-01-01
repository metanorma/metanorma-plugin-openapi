# frozen_string_literal: true

module Metanorma
  module Plugin
    module Openapi
      autoload :VERSION, "metanorma/plugin/openapi/version"
      autoload :Renderer, "metanorma/plugin/openapi/renderer"
      autoload :Splicer, "metanorma/plugin/openapi/splicer"
    end
  end
end

require_relative "openapi/model_hook"
