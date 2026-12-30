# frozen_string_literal: true

module Metanorma
  module Plugin
    module Openapi
      autoload :VERSION, "metanorma/plugin/openapi/version"
      autoload :Renderer, "metanorma/plugin/openapi/renderer"
      autoload :Preprocessor, "metanorma/plugin/openapi/preprocessor"
      autoload :ExtensionGroup, "metanorma/plugin/openapi/extension_group"
      autoload :Splicer, "metanorma/plugin/openapi/splicer"

      # The seal rejects an extension group registered from a non-main
      # Ractor; this gem rejects it too, with the load-time reason.
      WORKER_REGISTRATION_ERROR =
        "register_extension! registers an Asciidoctor extension group " \
        "and resolves this gem's autoloads: both are load-time " \
        "operations and cannot run outside the main Ractor"

      class << self
        # Registers the +[openapi]+ extension group with Asciidoctor and
        # resolves every autoload of this gem, in the calling Ractor.
        #
        # metanorma loads and seals the plugins in the main Ractor before
        # any worker spawns. Without the autoloads resolved there, the
        # first worker to reach an +[openapi]+ block would run +require+
        # under the global lock and define this gem's load-time constants
        # (+Renderer::MONOREPO+) from outside the main Ractor. Call this
        # once, at load time, before the seal.
        #
        # Returns self.
        def register_extension!(name: "metanorma-plugin-openapi")
          unless Ractor.current == Ractor.main
            raise Ractor::IsolationError, WORKER_REGISTRATION_ERROR
          end

          require "asciidoctor/extensions"
          Preprocessor
          Renderer
          ::Asciidoctor::Extensions.register(name, ExtensionGroup)
          self
        end
      end
    end
  end
end

require_relative "openapi/model_hook"
