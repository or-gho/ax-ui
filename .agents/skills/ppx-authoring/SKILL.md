---
name: ppx-authoring
description: Authoring idiomatic OCaml ppxlib extensions ([% ... ]) and type derivers ([@@ ... ]) for ax-ui while preserving acyclic DAG boundaries, paired assert airlocks, and native dune runtest execution.
---

# PPX Authoring (`ppxlib`) in `ax-ui`

## 1. Core Principles
- **Emit idiomatic OCaml:** Generated ASTs must read like hand-written OCaml — explicit types, standard variants/records/functions, clear naming, `t`-last pipeable signatures where applicable, functions `< 40` lines, nesting `<= 3`, and zero `Obj.magic`.
- **Two-stage rollout:**
  1. `[@@ ... ]` type-level attributes first (deriving types/validators/helpers from `type_declaration`).
  2. `[% ... ]` extension nodes second (expanding expressions/nodes into idiomatic OCaml values/views).
- **Strict DAG & native tests:** Never add `js_of_ocaml` or `wasm_of_ocaml` to `ax-ui`, `ax-ui.html`, `ax-ui.style`, or `ax-ui.dom`. Keep `dune runtest` fast and native — generated code must compile under plain `ocamlfind ocamlopt` and under both `js`/`wasm` dune modes.
- **Backend-agnostic output:** Expansions reference only public contracts (`Ax_ui.node`/`Ax_html.node`, `Ax_ui.el`/`text`/`attr`, `Ax_style.t`, `Ax_types`, `Ax_router`, `Signal.t`, `Client_router`, `'doc dom_backend`). Never emit `##`/`##.`/`new%js` — browser syntax stays quarantined inside `lib/dom_js`.

## 2. How `ppxlib` Transformations Are Built
- **`[@@ ... ]` Type Derivers (`Ppxlib.Deriving`):**
  - Build generators with `Ppxlib.Deriving.Generator.V2.make` for structure items (`str_type_decl`) and signature items (`sig_type_decl`), then register with `Ppxlib.Deriving.add "<name>" ~str_type_decl ~sig_type_decl`.
  - Match attributes cleanly using `Ppxlib.Attribute.declare` and `Ast_pattern`.
  - Generated items must carry `(** ... *)` docstrings above every `type`/`val` (Warning 50) and paired `assert` preconditions/postconditions where the contract has runtime invariants (per `.agents/skills/paired-contracts/SKILL.md`).
- **`[% ... ]` Extension Nodes (`Ppxlib.Extension.V3`):**
  - Declare extensions via `Ppxlib.Extension.V3.declare "<name>" context pattern expand` (or `declare_inline` for item lists) across `Extension.Context.{expression,pattern,structure_item,signature_item}`.
  - Extract payloads with `Ast_pattern` and locations via `Expansion_context.Extension.extension_point_loc ctxt`.
  - Register with `Ppxlib.Driver.register_transformation ~name:"..." ~extensions:[ext]`.
- **Placement:** the ppx lives outside `lib/*` (working dir `ppx/`); it is a build-time tool — no `ax-ui*` library may depend on it at runtime.

## 3. Quality & Airlock Checklist
- Functions `< 40` lines, nesting depth `<= 3`; generated code follows `.ocamlformat` (Jane Street profile) — run `dune fmt` and confirm the promoted tree is clean.
- Paired `assert` invariants on generated runtime contracts (e.g. smart constructors keep the callee-side pre/postcondition asserts; parsers assert the same key-charset/shape invariants the hand-written helpers assert).
- Text/attribute payloads desugar through `Ax_ui.text`/`Ax_ui.attr` — never raw children or non-`string` attribute values; reject ill-typed payloads with a located error at the extension point.
- Verify with `ppx_expect` inline tests inside `(library ... (inline_tests))` stanzas and `QCheck` round-trips for generated codecs; never `QCheck.assume`.
- Run `dune fmt`, `dune build @check`, `dune build @all`, `dune runtest`, and `dune build example/dom_js/main.bc.js example/dom_js/main.bc.wasm.js` when the example is affected; confirm zero `*.corrected` files outside `_build/`.
