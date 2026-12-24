# metanorma-plugin-openapi

Renders [OpenAPI](https://spec.openapis.org) documents as normative
Metanorma sections — the `[openapi,path=...]` preprocessor and renderer
over [lutaml-openapi](https://github.com/lutaml/lutaml-openapi).

```adoc
[openapi,path=openapi.yaml]
--
--
```

The splice runs as an Asciidoctor preprocessor, so the rendered
schemas, operations and property tables become real numbered sections
of the document (TOC and cross-references included).

CommonMark descriptions are converted to AsciiDoc through the coradoc
monorepo when present; otherwise they pass through with the inline
link bridge applied.

## Registration

metanorma compiles documents in non-main Ractors, so the plugin is
registered in the main Ractor before any worker spawns:

```ruby
require "metanorma/plugin/openapi"
Metanorma::Plugin::Openapi.register_extension!
```

That call registers the Asciidoctor extension group and resolves the
gem's autoloads in one place. Calling it from a non-main Ractor raises
`Ractor::IsolationError`.
