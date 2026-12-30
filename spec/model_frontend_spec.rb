# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"
require "metanorma/plugin/openapi/model/source"

# The model front-end specs run the plugin without Asciidoctor: the
# directive splice is driven by the Ceradoc before_parse hook. The
# integration examples need metanorma's source front end, so they are
# skipped in this gem's own bundle (which does not depend on metanorma)
# and run in the mxg plugin runner bundle.
OPENAPI_MODEL_FRONTEND = begin
  in_bundle = defined?(Bundler) &&
    Bundler.definition.dependencies.any? { |dep| dep.name == "metanorma" }
  in_bundle && begin
    require "metanorma"
    require "metanorma-utils"
    require "metanorma/document/builder"
    true
  rescue LoadError
    false
  end
end

RSpec.describe Metanorma::Plugin::Openapi::Model::Source do
  fixtures = File.expand_path("fixtures", __dir__)
  fixture = File.join(fixtures, "ogcapi-features-1-oas31.yaml")
  docfile = File.join(fixtures, "document.adoc")

  def process(text, docfile:)
    described_class.new(docfile: docfile).process(text)
  end

  it "replaces the directive envelope with the rendered sections" do
    adoc = process(<<~ADOC, docfile: docfile)
      = Features

      == Scope

      [openapi,path=ogcapi-features-1-oas31.yaml]
      --
      --

      == After

      Closing.
    ADOC

    expect(adoc).to start_with("= Features\n\n== Scope\n\n== Building Blocks")
    expect(adoc).to include("== Schemas")
    expect(adoc).to include("=== featureCollectionGeoJSON")
    expect(adoc).to include(".Properties of collection")
    expect(adoc).to end_with("== After\n\nClosing.\n")
    expect(adoc).not_to include("[openapi")
  end

  it "accepts a quoted path and attribute lists around the path" do
    quoted = process(
      "[openapi,path=\"ogcapi-features-1-oas31.yaml\"]\n--\n--\n",
      docfile: docfile,
    )
    expect(quoted).to include("== Schemas")

    with_attrs = process(
      "[openapi,role=api,path=ogcapi-features-1-oas31.yaml]\n--\n--\n",
      docfile: docfile,
    )
    expect(with_attrs).to include("== Schemas")
  end

  it "resolves a quoted path containing spaces" do
    Dir.mktmpdir do |dir|
      FileUtils.cp(fixture, File.join(dir, "api spec.yaml"))
      adoc = process("[openapi,path=\"api spec.yaml\"]\n--\n--\n",
                     docfile: File.join(dir, "document.adoc"))
      expect(adoc).to include("== Schemas")
    end
  end

  it "skips blank lines before the opening -- envelope" do
    adoc = process(
      "[openapi,path=ogcapi-features-1-oas31.yaml]\n\n\n--\n--\n",
      docfile: docfile,
    )
    expect(adoc).to include("== Schemas")
  end

  it "treats the closing -- as optional" do
    adoc = process("[openapi,path=ogcapi-features-1-oas31.yaml]\n--\n",
                   docfile: docfile)
    expect(adoc).to include("== Schemas")
  end

  it "raises when the opening -- envelope is missing" do
    expect do
      process("[openapi,path=ogcapi-features-1-oas31.yaml]\n",
              docfile: docfile)
    end.to raise_error(ArgumentError, /openapi block needs a -- -- envelope/)
  end

  it "raises when the directive has no path attribute" do
    expect do
      process("[openapi]\n--\n--\n", docfile: docfile)
    end.to raise_error(ArgumentError, /openapi block needs a path/)
  end

  it "splices every directive in a document" do
    adoc = process(<<~ADOC, docfile: docfile)
      [openapi,path=ogcapi-features-1-oas31.yaml]
      --
      --

      Between.

      [openapi,path=ogcapi-features-1-oas31.yaml]
      --
      --
    ADOC

    expect(adoc.scan("== Schemas").length).to eq(2)
    expect(adoc).to include("Between.")
  end

  it "leaves text without the directive unchanged" do
    source = "= Plain\n\n== Scope\n\nNo API here.\n"
    expect(process(source, docfile: docfile)).to eq(source)

    bare = "= Plain\n\nNo trailing newline"
    expect(process(bare, docfile: docfile)).to eq(bare)

    other = "[opencv,path=x.yaml]\n--\n--\n"
    expect(process(other, docfile: docfile)).to eq(other)
  end

  it "anchors relative paths at the docfile directory" do
    Dir.mktmpdir do |dir|
      sub = File.join(dir, "apis")
      Dir.mkdir(sub)
      FileUtils.cp(fixture, File.join(sub, "api.yaml"))
      adoc = process("[openapi,path=api.yaml]\n--\n--\n",
                     docfile: File.join(sub, "document.adoc"))
      expect(adoc).to include("== Schemas")
    end
  end
end

RSpec.describe Metanorma::Plugin::Openapi::ModelHook do
  it "registers a Ceradoc before_parse hook" do
    ids = Ceradoc::Hooks.list(:before_parse).map { |hook| hook[:id] }
    expect(ids).to include("metanorma-plugin-openapi-model")
  end

  it "leaves text unchanged outside an AsciiDoc source context" do
    source = "[openapi,path=nowhere.yaml]\n--\n--\n"
    expect(described_class.call(source, :asciidoc)).to eq(source)
    expect(described_class.call(source, :markdown)).to eq(source)
  end

  it "ignores non-AsciiDoc formats inside an AsciiDoc source context" do
    skip "metanorma is not in this bundle" unless OPENAPI_MODEL_FRONTEND

    Dir.mktmpdir do |dir|
      source = "[openapi,path=nowhere.yaml]\n--\n--\n"
      result = Metanorma::Document::Builder::Source
        .with_document_context(base_dir: dir,
                               docfile: File.join(dir, "document.adoc")) do
          described_class.call(source, :markdown)
        end
      expect(result).to eq(source)
    end
  end
end

RSpec.describe "OpenAPI directive through the model front end" do
  fixtures = File.expand_path("fixtures", __dir__)
  fixture = File.join(fixtures, "ogcapi-features-1-oas31.yaml")
  docfile = File.join(fixtures, "document.adoc")

  before do
    skip "metanorma is not in this bundle" unless OPENAPI_MODEL_FRONTEND
  end

  it "expands the directive through Source.parse into Ceradoc sections" do
    source = <<~ADOC
      = Features

      == Scope

      [openapi,path=ogcapi-features-1-oas31.yaml]
      --
      --

      == After
    ADOC

    core = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, base_dir: fixtures, docfile: docfile
    )
    titles = Ceradoc::Query.query(core, "section").to_a.map(&:title)
    expect(titles).to include(
      "Building Blocks specified in OGC API - Features - Part 1: Core",
      "Schemas", "collection", "After"
    )
  end

  it "expands a directive inside an included file with the shared context" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "part.adoc"), <<~ADOC)
        == Included API

        [openapi,path=#{fixture}]
        --
        --
      ADOC

      core = Metanorma::Document::Builder::Source.parse(
        "= Main\n\ninclude::part.adoc[]\n",
        format: :asciidoc, base_dir: dir,
        docfile: File.join(dir, "main.adoc"), resolve_includes: true
      )
      titles = Ceradoc::Query.query(core, "section").to_a.map(&:title)
      expect(titles).to include("Included API", "Schemas")
    end
  end

  it "compiles through Metanorma::Compile with frontend: :model" do
    skip "Metanorma::Compile unavailable" unless defined?(Metanorma::Compile)

    Dir.mktmpdir do |dir|
      FileUtils.cp(fixture, File.join(dir, "api.yaml"))
      doc = File.join(dir, "document.adoc")
      File.write(doc, <<~ADOC)
        = OpenAPI Test

        == Scope

        [openapi,path=api.yaml]
        --
        --

        == After

        Closing.
      ADOC

      compile = Metanorma::Compile.new
      compile.compile(doc, type: :standoc, frontend: :model,
                           extension_keys: [:xml], agree_to_terms: true,
                           install_fonts: false)
      expect(compile.errors).to be_empty

      xml = File.read(File.join(dir, "document.xml"))
      expect(xml).to include("Building Blocks specified in OGC API")
      expect(xml).to include("featureCollectionGeoJSON")
      expect(xml).to include("After")
      expect(xml).to include("Closing.")
    end
  end
end
