# `ax-ui` PPX Phase — Scoping

This directory scopes the syntactic-extension phase of `ax-ui`. No code
lives here yet; this document fixes the expansion contracts so
implementation slices stay small and the acyclic DAG is preserved.
Authoring mechanics (ppxlib derivers, extension nodes, airlock
checklist) live in `.agents/skills/ppx-authoring/SKILL.md`.

## Placement & DAG rules

- A future preprocessor will be a **separate opam-visible ppx library**
  (working name `ax-ui.ppx`), built with `ppxlib` (0.39, already in the
  `general` switch). It must **not** live inside `lib/*` and must not be
  a dependency of `ax-ui`, `ax-ui.html`, `ax-ui.style`, or `ax-ui.dom` —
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

Candidate attributes (names provisional):

- `[@@ax.routes]` on a variant/record of route names → generates a
  route table fragment compatible with `Ax_ui.routes` (which returns
  `('a routes, string) result`) plus a typed `route_label`-style
  matcher. Expansion emits explicit `type`/`let` bindings — no
  functor, no first-class module tricks.
- `[@@ax.sse]` on a record describing an SSE payload → generates
  `Ax_types.Sse.event` construction code (reusing the smart
  constructor, preserving its `Invalid_argument` airlocks on `\r`/`\n`/
  `\x00` and negative `retry_ms`).
- `[@@ax.query]` on a record → generates `(string * string) list` ↔
  record codecs matching `Ax_dom_js_history.parse_query` output
  (no percent-decoding; duplicates preserved as list order).

Rules for every `[@@ ... ]` expansion:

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
   inline tests inside `(library ... (inline_tests))` stanzas, matching
   the existing `test/ui` convention.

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
