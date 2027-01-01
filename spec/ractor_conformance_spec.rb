# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "tmpdir"

# Ractor contract (metanorma-plugin-openapi#33): metanorma compiles
# documents in non-main Ractors, so the OpenAPI plugin's public API has
# to run there.
#
# Every example runs in a child Ruby process: once a process has spawned a
# Ractor, later examples in it can fail on lazy class-level state, so the
# suite process never creates one.
RSpec.describe "Ractor conformance" do
  # The main-Ractor load step every example runs before the worker
  # spawns: resolve the gem's autoloads there so the worker reads the
  # loaded constants instead of running require itself.
  def register_prelude
    "Metanorma::Plugin::Openapi::Renderer\n"
  end

  # Runs the block inside Ractor.new in a fresh process and returns its
  # printed result.
  def in_child_ractor(args, body, prelude: register_prelude)
    run_script(<<~SCRIPT, prelude: prelude)
      ractor = Ractor.new(*#{args.inspect}) { |*a| #{body} }
      # Ractor#take became Ractor#value in Ruby 4.0.
      print(RUBY_VERSION.start_with?('3.') ? ractor.take : ractor.value)
    SCRIPT
  end

  # Runs a script in a fresh child process (its main Ractor) and returns
  # the printed result.
  def run_script(body, prelude: "")
    script = +"require \"metanorma/plugin/openapi\"\n"
    script << prelude
    script << body

    out, err, status = Open3.capture3(RbConfig.ruby, "-Ilib", "-e", script)
    raise "#{err}#{out}" unless status.success?

    out
  end

  # `args` travels as the Ractor argument and `source` is the Ruby
  # expression the worker reads the OpenAPI text from: a fixture goes as
  # its path and is read in the worker (the whole text would overflow the
  # Windows command line), an inline document as `a[0]`.
  def render_in_ractor(args, source)
    in_child_ractor(
      args,
      "doc = Lutaml::Openapi.parse(#{source}); " \
      "Metanorma::Plugin::Openapi::Renderer.new(doc).render",
    )
  end

  it "renders the OGC API - Features fixture in a non-main Ractor" do
    fixture = File.expand_path("fixtures/ogcapi-features-1-oas31.yaml",
                               __dir__)
    result = render_in_ractor(fixture, "File.read(a[0])")

    expect(result).to start_with(
      "== Building Blocks specified in OGC API - Features - Part 1: Core",
    )
    expect(result).to include("API version: 3.1.1")
    expect(result).to include("== Schemas")
    expect(result).to include("=== featureCollectionGeoJSON")
    expect(result).to include(".Properties of collection")
    expect(result).to include("|crs |`array` |")
  end

  it "renders schemas and paths of an inline document in a non-main Ractor" do
    yaml = <<~YAML
      openapi: 3.1.0
      info:
        title: Features in a Ractor
      components:
        schemas:
          thing:
            type: object
            properties:
              name:
                type: string
      paths:
        /collections:
          get:
            summary: Collections
    YAML
    result = render_in_ractor(yaml, "a[0]")

    expect(result).to start_with("== Features in a Ractor")
    expect(result).to include("API version: 3.1.0")
    expect(result).to include("=== thing")
    expect(result).to include("|name |`string` |")
    expect(result).to include("== Paths")
    expect(result).to include("=== GET /collections")
    expect(result).to include("Collections")
  end

  it "expands the directive through the model front end in a " \
     "non-main Ractor" do
    fixture = File.expand_path("fixtures/ogcapi-features-1-oas31.yaml",
                               __dir__)
    Dir.mktmpdir do |dir|
      result = in_child_ractor(
        [dir, fixture],
        "source = \"[openapi,path=\#{a[1]}]\n--\n--\n\"; " \
        "Metanorma::Plugin::Openapi::Model::Source" \
        ".new(docfile: File.join(a[0], \"document.adoc\"))" \
        ".process(source)",
        prelude: "require \"metanorma/plugin/openapi/model/source\"\n" \
                 "Metanorma::Plugin::Openapi::Renderer\n",
      )

      expect(result).to include("== Schemas")
      expect(result).to include("=== featureCollectionGeoJSON")
    end
  end

  it "loads the gem without Asciidoctor" do
    result = run_script("print defined?(::Asciidoctor).inspect")

    expect(result).to eq("nil")
  end
end
