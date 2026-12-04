# `ax-ui` PPX Phase — Scoping

This directory holds the syntactic-extension phase of `ax-ui`. The first
deriver, `[@@deriving ax_query]`, is implemented in `ax_ui_ppx.ml` with
`ppx_expect` snapshots in `test/`; remaining candidates stay scoped here
so implementation slices stay small and the acyclic DAG is preserved.
Authoring mechanics (ppxlib derivers, extension nodes, airlock
checklist) live in `.agents/skills/ppx-authoring/SKILL.md`.

## Placement & DAG rules

- The preprocessor is a **separate ppx library** (`ppx/`, `(kind
  ppx_deriver)`, module `Ax_ui_ppx`), built with `ppxlib` (0.39, already
  in the `general` switch). It is **not** inside `lib/*` and is **not** a
  dependency of `ax-ui`, `ax-ui.html`, `ax-ui.style`, or `ax-ui.dom` —
  those libraries stay free of both `js_of_ocaml`/`wasm_of_ocaml` **and**
  of the ppx (ppx is a build-time tool; runtime code must compile
  without it).
- Expansion targets are the **public contracts** already on `main`:
  `Ax_ui.node` (= `Ax_html.node`), `Ax_ui.el`, `Ax_ui.text`,
  `Ax_ui.attr`, `Ax_ui.with_style`, `Signal.t`, `Client_router`, and the
  `'doc dom_backend` record (`mount`/`unmount`).
- `ax_dom` (headless shim) and `ax_dom_js` (browser) both satisfy
  `dom_backend`; expansions must therefore produce **backend-agnostic
  OCaml** — plain function calls and data — never `##`/`##.`/`new%js`
  syntax (that stays quarantined inside `lib/dom_js`).

## Stage 1 — `[@@ ... ]` type-level attributes

Goal: derive idiomatic OCaml types/helpers from type declarations.

### Implemented: `[@@deriving ax_query]`

`ax_ui_ppx.ml` registers `ax_query` via `Ppxlib.Deriving.add` +
`Deriving.Generator.V2.make_noarg` for both `str_type_decl` and
`sig_type_decl`. Applied to a record type whose fields are all `string`
or `string option`, it generates:

```ocaml
val of_query_pairs : (string * string) list -> t
```

Semantics (matching `Ax_dom_js_history.parse_query` output):

- First pair matching a key wins — `List.assoc_opt`/`List.mem_assoc`
  head-match, so duplicate keys are ignored after the first occurrence.
- Values are used verbatim — **no percent-decoding**.
- Unknown keys are ignored.
- Missing key for a required `string` field raises
  `Invalid_argument "ax_query: missing required query key \"<key>\""`.
- `string option` fields yield `None` when the key is absent.

The generated body is a nested `let` chain (`let <field> = <lookup> in
... let result = { ... } in assert ...; result`) — idiomatic OCaml, no
first-class-module or functor tricks. Generated `assert`s encode the
contract: required fields assert `List.assoc_opt k pairs = Some v`;
optional fields assert key-presence iff `Some`. Rejected inputs raise
located errors (`Astlib.Location.raise_errorf`): non-record kinds,
empty records, type parameters, fields that are not `string` /
`string option`, and multi-declaration groups.

**Naming note:** the logical feature is `ax.query`, but
`[@@deriving <name>]` payloads parse `<name>` as an OCaml expression
(`Pexp_ident` longident), so a lowercase dotted name like `ax.query`
lexes as field access and is unparseable. The deriver is therefore
registered as `ax_query` (`Lident "ax_query"`), matching the
`[@@deriving yojson]`/`[@@deriving sexp]` convention. A literal
`[@@ax.query]` attribute form remains possible later via
`Attribute.declare_flag "ax.query" Attribute.Context.type_declaration`
+ `Context_free.Rule.attr_*_type_decl` (suffix matching means both
`[@@ax.query]` and `[@@query]` would match) if the Architect prefers
attribute syntax over `[@@deriving]` composition.

### Remaining Stage 1 candidates (names provisional)

- `[@@deriving ax_routes]` (or `[@@ax.routes]`) on a variant/record of
  route names → generates a route table fragment compatible with
  `Ax_ui.routes` (which returns `('a routes, string) result`) plus a
  typed `route_label`-style matcher. Expansion emits explicit
  `type`/`let` bindings — no functor, no first-class module tricks.
- `[@@deriving ax_sse]` (or `[@@ax.sse]`) on a record describing an SSE
  payload → generates `Ax_types.Sse.event` construction code (reusing
  the smart constructor, preserving its `Invalid_argument` airlocks on
  `\r`/`\n`/`\x00` and negative `retry_ms`).

Rules for every `[@@ ... ]` / `[@@deriving ... ]` expansion:

1. **Idiomatic OCaml only** — generated code must read like hand-written
   house style: labeled args where natural, `t`-last pipes preserved,
   functions `< 40` lines, nesting `<= 3`.
2. **Paired `assert` airlocks** — generated smart constructors keep the
   precondition/postcondition `assert` pairs mandated by AGENTS.md §5;
   generated parsers assert on the same invariants the hand-written
   helpers already assert (e.g. `parse_query` key charset).
3. **No `Obj.magic`, no `external`, no `js_of_ocaml` references** in
   generated code — it must compile under plain `ocamlfind ocamlopt`
   and under both `js`/`wasm` dune modes.
4. **Snapshot-testable** — expansions verified with `ppx_expect`
   inline tests inside `(library ... (inline_tests))` stanzas. Note:
   `let%expect_test` bodies must be `;`-separated statement sequences
   ending in `[%expect]` (it captures printed stdout); a bare
   `expr [%expect]` parses as function application.

## Stage 2 — `[% ... ]` expression/node extensions

Goal: desugar view syntax into `Ax_ui.node` values consumed by
`Signal.t` + `Ax_ui.bind_with`/`bind_dom`.

Candidate extensions (names provisional):

- `[%html| <h1>"Title" </h1> |]`-style quoted payloads →
  `Ax_ui.el "h1" [Ax_ui.text "Title"]`, with attributes mapping to
  `Ax_ui.attr key value node` and `Ax_ui.with_style` for style blocks.
- `[%node| ... |]`-style structured payloads → nested `el`/`text`/
  `attr` calls; interpolation holes expand to `Signal.map`-friendly
  `'a -> node` functions so `bind_with` re-renders on signal change.
- `[%route| ... |]`-style payloads → `Client_router`-compatible
  `route_result -> node` functions.

Rules for every `[% ... ]` expansion:

1. **Pure value desugaring** — output is ordinary OCaml expressions of
   type `Ax_ui.node` (or `'a -> Ax_ui.node` for interpolated views);
   the ppx emits **no** side effects, no DOM access, no `Signal`
   mutation — reactivity stays in `Signal`/`bind_with`.
2. **Backend-agnostic** — generated code references only `Ax_ui`/
   `Ax_html`/`Ax_style`/`Ax_types`/`Ax_router` names; whether the
   consumer mounts via `Ax_dom` or `Ax_dom_js.dom_backend` is decided
   at the `bind_with` call site, not in the expansion.
3. **Escaping & airlocks** — text payloads go through `Ax_ui.text`
  (never raw `el` children); attribute values are `string` only —
  non-string interpolation must desugar to a `string` conversion at the
  expansion site or be rejected with a located error.
4. **`ppx_expect` snapshots** for every extension form, plus `QCheck`
  round-trip tests where a codec is generated (Stage 1).

## Non-goals (explicit)

- No virtual-DOM diffing, keyed lists, or client-side hydration — the
  existing `bind_with` remount model stays.
- No CSS-in-OCaml DSL beyond what `Ax_style` already provides; `[% ... ]`
  may *reference* `Ax_style.t` values but must not invent new style
  semantics.
- No server-side streaming constructs — `Ax_types.Sse` remains the wire
  format; `Ax_dom_js_sse` remains the only `EventSource` client.
- No runtime dependency of `ax-ui*` on the ppx library.

## Verification bar for implementation slices

Each implementation slice must pass `dune fmt`, `dune build @check`,
`dune build @all @runtest`, `dune build example/dom_js/main.bc.js
example/dom_js/main.bc.wasm.js`, keep zero `*.corrected` outside
`_build/`, and preserve the acyclic lib DAG (`ax-ui` ← `ax-ui.html` ←
`ax-ui.style`/`ax-ui.dom`; `ax_dom_js` private on top; ppx standalone).
