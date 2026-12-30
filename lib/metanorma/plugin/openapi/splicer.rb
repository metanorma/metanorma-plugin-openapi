# frozen_string_literal: true

module Metanorma
  module Plugin
    module Openapi
      # Splices rendered AsciiDoc in place of an
      #
      #   [openapi,path=/to/document.yaml]
      #   --
      #   --
      #
      # envelope. The directive grammar is the plugin's own: an attribute
      # line matching {OPENAPI_ATTRS} and the `--` envelope that follows.
      # Both front ends drive this class — the Asciidoctor preprocessor and
      # the model front end's Ceradoc before_parse hook — so the two resolve
      # files and render sections identically.
      class Splicer
        OPENAPI_ATTRS = /\A\[openapi([,\]].*)?\]\s*\z/

        def initialize(base_dir)
          @base_dir = base_dir
        end

        # Replaces each `[openapi,...]` envelope in +lines+ with the
        # rendered sections and returns the resulting lines.
        def splice(lines)
          remaining = lines.dup
          out = []
          while (line = remaining.shift)
            if line.match?(OPENAPI_ATTRS)
              out.concat(consume_and_render(line, remaining))
            else
              out << line
            end
          end
          out
        end

        private

        def dashed?(line)
          line&.strip == "--"
        end

        def consume_and_render(attr_line, lines)
          envelope(lines) or
            raise ::ArgumentError,
                  "openapi block needs a -- -- envelope: #{attr_line}"
          source = attrs_path(attr_line)
          content = Renderer.new(load_document(source)).render
          content.split("\n")
        end

        # The closing -- is optional; a missing opening envelope raises
        # from consume_and_render
        def envelope(lines)
          lines.shift while lines.first && lines.first.strip.empty?
          return nil unless dashed?(lines.shift)

          body = []
          while (line = lines.shift) && !dashed?(line)
            body << line
          end
          body
        end

        def attrs_path(attr_line)
          path = attr_line[/path=("([^"]+)"|(\S+?))\]/, 2] ||
            attr_line[/path=("([^"]+)"|(\S+?))\]/, 3] ||
            attr_line[/path=([^\]\s]+)/, 1]
          raise ::ArgumentError, "openapi block needs a path" unless path

          path
        end

        # ::Lutaml — metanorma-plugin-lutaml defines
        # Metanorma::Plugin::Lutaml, which would capture a lexically scoped
        # Lutaml::Openapi lookup
        def load_document(source)
          ::Lutaml::Openapi.parse(
            ::File.read(::File.expand_path(source, @base_dir)),
          )
        end
      end
    end
  end
end
