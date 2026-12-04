# ax-ui

Typed UI library for the [`ax`](https://github.com/or-gho/ax) web framework:
pure HTML/CSS node trees, reactive signals, client-side routing, and a
pluggable DOM backend — with an optional PPX package for syntactic sugar.

**Status:** `0.2.0~preview` — preview release; APIs may change before `0.2.0`.

## Packages

| Opam package   | Libraries                                   | Contents |
| -------------- | ------------------------------------------- | -------- |
| `ax-ui`        | `ax-ui` (`Ax_ui`), `ax-ui.html`, `ax-ui.style`, `ax-ui.dom` | Typed node trees (`Ax_ui.node`/`Ax_html`), `Ax_style.t` class/inline styles, headless `Ax_dom` document model, signals (`Signal.t`), client router (`Client_router`) |
| `ax-ui-ppx`    | `ax-ui-ppx` (`Ax_ui_ppx`)                   | Build-time PPX: 3 type derivers + 5 expression extensions (see `ppx/README.md`) |

`ax-ui` depends on `ax (>= 0.1.0~alpha)` for `ax.types`/`ax.router`.

## Architecture & airlocks

- **Pure core:** `ax-ui`, `ax-ui.html`, `ax-ui.style`, and `ax-ui.dom` contain
  no `js_of_ocaml`, no `wasm_of_ocaml`, and no `ppxlib` — they compile under
  plain `ocamlopt` and stay backend-agnostic.
- **Browser runtime quarantined:** `js_of_ocaml`/`wasm_of_ocaml` live only in
  `lib/dom_js` (`ax_dom_js`), which implements the `'doc dom_backend`
  contract (`mount`/`unmount`). The headless `ax_dom` shim satisfies the same
  contract for native tests.
- **PPX is build-time only:** no `ax-ui*` library depends on `ax-ui-ppx`;
  expansions emit plain calls into the public `Ax_ui`/`Ax_html`/`Ax_style`
  contracts.

## Zero-PPX ergonomics

Everything works without the preprocessor:

```ocaml
open Ax_ui

let page =
  el "div" [ el "h1" [ text "Hello" ]; el "p" [ text "world" ] ]
  |> attr "class" "container"
  |> with_style (Ax_style.class_ "page")
```

Reactivity flows through `Signal.t` and `Client_router`; DOM mounting goes
through `bind_dom`/`bind_with` against any `dom_backend`.

## PPX (optional)

`ax-ui-ppx` adds `[@@deriving ax_query]` / `ax_sse` / `ax_routes` type
derivers and `[%ax.el]` / `[%ax.text]` / `[%ax.attr]` / `[%html {| ... |}]` /
`[%ax.styled]` expression extensions. Full contracts, payload rules, and
consumer recipe: **[`ppx/README.md`](ppx/README.md)**.

## Build & test

Requires OCaml >= 5.5, dune >= 3.17.

```sh
dune build @check          # typecheck all boxes
dune build @all @runtest   # build everything + native tests
dune runtest               # native test suite (ppx_expect snapshots + QCheck)
dune fmt                   # ocamlformat (Jane Street profile)

# Browser example targets (js + wasm)
dune build example/dom_js/main.bc.js example/dom_js/main.bc.wasm.js
```

## License

Apache-2.0 — see [LICENSE](LICENSE).
