# frozen_string_literal: true

require "ceradoc"

module Metanorma
  module Plugin
    module Openapi
      # Model-front-end entry point: registers the plugin's source
      # preprocessing as a generic Ceradoc before_parse hook. The hook is a
      # no-op unless the model front end has set a document source context,
      # so other Ceradoc uses stay untouched.
      module ModelHook
        HOOK_NAME = "metanorma-plugin-openapi-model"
        CONTEXT_ATTRIBUTE = "openapi_model_source"

        class << self
          def register!
            return if @registered
            return unless defined?(::Ceradoc::Hooks)

            ::Ceradoc::Hooks.register(
              :before_parse, name: HOOK_NAME
            ) do |text, format:, **|
              ModelHook.call(text, format)
            end
            @registered = true
          end

          def call(text, format)
            return text unless asciidoc_format?(format)

            context = source_context
            return text unless context

            source_for(context).process(text)
          end

          private

          def asciidoc_format?(format)
            %w[asciidoc adoc ascii_doc].include?(format.to_s)
          end

          def source_context
            return unless defined?(::Metanorma::Document::Builder::Source)

            ::Metanorma::Document::Builder::Source.document_context
          end

          def source_for(context)
            context.attributes[CONTEXT_ATTRIBUTE] ||= begin
              require_relative "model/source"
              Model::Source.new(docfile: context.docfile)
            end
          end
        end
      end
    end
  end
end

Metanorma::Plugin::Openapi::ModelHook.register!
