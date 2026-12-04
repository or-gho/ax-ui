# `ax-ui` PPX Phase — Scoping

This directory holds the syntactic-extension phase of `ax-ui`. All three
Stage-1 derivers — `[@@deriving ax_query]`, `[@@deriving ax_sse]`, and
`[@@deriving ax_routes]` — plus the Stage-2 expression extensions
`[%ax.el]`, `[%ax.text]`, `[%ax.attr]`, `[%html {| ... |}]`, and
`[%ax.styled]` are implemented in `ax_ui_ppx.ml` with `ppx_expect`
snapshots (including compile-error rejection cases) in `test/`; further
Stage-2 `[% ... ]` extensions remain scoped below so implementation
slices stay small and the acyclic DAG is preserved.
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

## Opam packaging (`ax-ui-ppx`)

The ppx ships as its own opam package, `ax-ui-ppx`, separate from
`ax-ui` — opam package names cannot contain dots, so it is not
`ax-ui.ppx`:

- `dune-project` declares `(package (name ax-ui-ppx) ...)` with
  `(depends (ocaml (>= 5.5)) (dune (>= 3.17)) (ppxlib (>= 0.39)))`;
  `generate_opam_files true` emits `ax-ui-ppx.opam` next to
  `ax-ui.opam` (do not hand-edit it).
- `ppx/dune` attaches the library via `(public_name ax-ui-ppx)` on the
  existing `(kind ppx_deriver)` stanza — dune derives the package
  membership from the first component of the public name.
- Install layout: `dune build @install` places the artifacts in
  `_build/install/default/lib/ax-ui-ppx/` (`ax_ui_ppx.cma/.cmxa/.cmxs`,
  `.cmi/.cmt/.cmti`, `.mli`, `.ml`) plus a generated `META` with
  `library_kind = "ppx_deriver"` and
  `ppxopt(-ppx_driver,-custom_ppx) = "ppx_deriving,package:ax-ui-ppx"`.
  The `ppx/test` library has no `public_name`, so test-only code is
  never installed.

Downstream consumers depend on **both** packages but link only `ax-ui`:

```lisp
;; consumer dune-project
(package
 (name my-app)
 (depends (ax-ui (= "<version>")) (ax-ui-ppx (= "<version>"))))
```

```lisp
;; consumer dune
(executable
 (name main)
 (libraries ax-ui)      ;; generated code calls Ax_ui.* / Ax_html.*
 (pps ax-ui-ppx))       ;; enables [%ax.el] / [%ax.text] / [%ax.attr]
```

The boundary stays one-directional: `ax-ui`, `ax-ui.html`,
`ax-ui.style`, and `ax-ui.dom` must never depend on `ax-ui-ppx` (or on
`ppxlib`), and `ax-ui-ppx` must never depend on any `ax-ui*` library —
expansions reference `Ax_ui.*` names resolved in the *consumer's*
context, so the opam dependency on `ax-ui` would be circular at the
build level and is intentionally absent. The only in-repo link to
`ax_ui_ppx` is `ppx/test`, which is not installed.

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

### Implemented: `[@@deriving ax_sse]`

Registered the same way (`Deriving.add` + `Generator.V2.make_noarg`,
str + sig). Two declaration shapes are accepted, both generating a
matched encode/decode pair:

```ocaml
val to_sse_event : t -> Ax_types.Sse.event
val of_sse_event : Ax_types.Sse.event -> t
```

**Record shape** — a record describing an SSE payload: required
`data : string`, optional `event`/`id` (`string` or `string option`),
optional `retry_ms` (`int` or `int option`). `string`/`int` fields are
passed as `~event:`/`~id:`/`~retry_ms:` (always present);
`string option`/`int option` fields are forwarded as `?event:`/`?id:`/
`?retry_ms:` verbatim.

**Variant shape** — a non-empty variant where each constructor maps to
one SSE event: the constructor name lowercased via
`String.lowercase_ascii` becomes the `event` field, a single `string`
payload becomes `data`, and a payload-free constructor emits `data:""`.

```ocaml
type deploy_event =
  | Started of string
  | Step of string
  | Done
[@@deriving ax_sse]
(* Started "api-1"  -> Sse.event ~event:"started" ~data:"api-1"
   Done             -> Sse.event ~event:"done" ~data:"" *)
```

Variant constructors with other payload shapes — non-`string` types,
arity ≠ 1, tuples, or inline records — are rejected with a located
error at the constructor.

Both shapes delegate to the `Ax_types.Sse.event` smart constructor,
preserving its `Invalid_argument` airlocks on CR/LF/NUL in `event`/`id`
and negative `retry_ms`; a paired `assert` checks `data` round-trips
verbatim. Rejections: other field names/types, invalid variant payload
shapes, non-record/non-variant kinds, empty records/variants, type
parameters, multi-declaration groups.

`of_sse_event` inverts `to_sse_event`. For records, `data` maps to the
required `data` field; `event`, `id`, and `retry_ms` feed the
corresponding fields — a non-option field (`string`/`int`) requires
the SSE field to be present and raises
`Invalid_argument "ax_sse: missing required SSE field \"<name>\""`
otherwise, while `string option`/`int option` fields pass through
verbatim. For variants, the event name — `e.event`, or `"message"`
when absent per the SSE spec — selects the constructor by its
lowercased name; an unmatched name raises
`Invalid_argument "ax_sse: unknown SSE event \"<name>\""`. Variant
decode is lossy for constant constructors (incoming `data` is
discarded) and for events carrying `id`/`retry_ms` (the variant
encoder never emits them).

### Implemented: `[@@deriving ax_routes]`

Registered identically. Applied to a **non-empty variant** whose
constructors each carry a `string * string` payload —
`(method name, path pattern)` — it generates:

```ocaml
val to_entry : t -> (Ax_types.Method.t * string * t)
val route_label : t -> (string, string) result
```

`to_entry` converts the method name via `Ax_types.Method.of_string`
and returns the constructor itself as the route-table value, so
`List.map to_entry routes` feeds `Ax_ui.routes` directly and
`Ax_ui.route_lookup`'s `Matched` carries the typed route constructor.
A paired `assert` verifies payload identity; `route_label` delegates
to `Ax_ui.route_label`, preserving pattern validation. Rejections:
non-variant kinds, empty variants, constructors without exactly a
`string * string` payload (constant, wrong arity/types, inline-record
payloads all error at the constructor location), type parameters,
multi-declaration groups.

### Stage 1 status & rejection-test harness

All three Stage-1 derivers are implemented and snapshot-tested.
Deriver rejections are **compile-time** `Location.Error`s, so they
cannot live in the same compilation unit as `let%expect_test`; the
test suite instead writes fixture `.ml` files and expands them with
dune's generated ppx driver:

```sh
ppx.exe -impl <fixture>.ml -null
```

`ppx/test/test_ax_ui_ppx.ml` discovers the driver by scanning
`.ppx/*/ppx.exe` (and `default/.ppx/*/ppx.exe`) upward from the test
sandbox cwd for the binary containing `ax_ui_ppx`, captures stderr,
and snapshots the located `Error: [@deriving ...]` diagnostics —
covering non-record/non-variant kinds, type parameters, invalid
fields/payloads, and multi-declaration groups for all three derivers.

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

#### Snapshot promotion workflow (`dune runtest` → `dune promote`)

`ppx_expect` does **not** rewrite `[%expect]` blocks in place. When an
inline test's actual output differs from the snapshot, the runner
stages a corrected copy of the whole source file under
`_build/.promotion-staging/<dir>/<file>.ml` (visible as
`_build/.promotion-staging/...` after `dune runtest`), and the test
reports the diff. `dune promote` then copies the staged file over the
source:

```sh
dune runtest   # inspect the reported diff first
dune promote   # apply _build/.promotion-staging/* to the source tree
```

Always **inspect the diff before promoting** — an unexpected snapshot
change may indicate a regression, not a stale snapshot (AGENTS.md §5).

Run tests **only through `dune runtest`/`dune build @runtest`**, never
by invoking `inline-test-runner.exe` (or `ppx.exe`) manually:

- The runner executes inside a dune sandbox
  (`_build/.sandbox/<hash>/default/...`) whose cwd lacks the repo
  root; `ppx_driver`'s upward `.ppx/` scan and the rejection
  harness's fixture writes depend on that sandbox layout. Run from a
  mismatched cwd (e.g. the source dir or repo root) and driver
  discovery fails with `ppx driver not found`, or fixture `.ml`
  files leak into the source tree.
- `ppx_expect` resolves the file to correct relative to the build
  dir; a manual run writes `*.ml.corrected` next to whatever cwd it
  was launched from — producing stray `.corrected` files that
  `just advance` refuses to checkpoint over.
- `ppx.exe -impl` exits 0 even when the ppx reports located errors;
  stderr text (not the exit code) is the rejection signal.

## Stage 2 — `[% ... ]` expression/node extensions

Goal: desugar view syntax into `Ax_ui.node` values consumed by
`Signal.t` + `Ax_ui.bind_with`/`bind_dom`.

### Implemented: `[%ax.el tag children attrs]`

Registered via `Ppxlib.Extension.V3.declare "ax.el"
Extension.Context.expression` with an
`Ast_pattern.(pstr (many __))` payload matcher — the payload parses as
`PStr` structure items, and the expander requires exactly one
attribute-free `Pstr_eval` item — wired in through
`Driver.register_transformation` (`Context_free.Rule.extension`), the
same driver that carries the Stage-1 derivers. The expression must be
an application spine of exactly three unlabeled items:

```ocaml
[%ax.el "h1" [Ax_ui.text "Title"] [("class", "title")]]
```

expands to ordinary OCaml (generated bindings use the improbable
`ax_el_*` prefix to avoid capture; each payload expression is
evaluated exactly once, in order):

```ocaml
let ax_el_tag = "h1" in
let ax_el_base = Ax_ui.el ax_el_tag [Ax_ui.text "Title"] in
let ax_el_result =
  List.fold_left
    (fun ax_el_n (ax_el_k, ax_el_v) -> Ax_ui.attr ax_el_k ax_el_v ax_el_n)
    ax_el_base
    [("class", "title")]
in
assert (Option.is_some (Ax_ui.tag ax_el_result));
ax_el_result
```

Type airlock is delegated to ordinary type checking: `tag` must be a
`string`, `children` an `Ax_ui.node list`, `attrs` a
`(string * string) list` — matching `Ax_ui.el`/`Ax_ui.attr` signatures
directly, so mistyped payloads fail at compile time with standard
errors. The `assert` postcondition verifies the attribute fold
preserved element-ness (`Ax_ui.tag` stays `Some _`). Malformed
payloads — non-evaluation items, multiple items, non-application
expressions, wrong item counts, or labeled arguments — raise a
located `Location.raise_errorf` at the extension point (snapshot-
covered for 0/1/4 args, labeled args, and `type` payloads). Note the
payload is the application-spine form `[%ax.el a b c]`;
`;;`-separated payload items produce multiple `Pstr_eval` items and
are rejected.

### Implemented: `[%ax.text s]`

Same registration mechanism (`Extension.V3.declare "ax.text"` +
`Driver.register_transformation`) and the same `pstr (many __)`
payload discipline: exactly one attribute-free `Pstr_eval` item.

```ocaml
[%ax.text "plain & <b>not markup</b>"]
```

expands to:

```ocaml
let ax_text_s = "plain & <b>not markup</b>" in
let ax_text_result = Ax_ui.text ax_text_s in
assert (Option.is_none (Ax_ui.tag ax_text_result));
ax_text_result
```

The payload must evaluate to a `string` — enforced by ordinary type
checking against `Ax_ui.text` (HTML escaping is `Ax_ui.text`'s job;
snapshots verify `&lt;b&gt;` → `&amp;lt;b&amp;gt;`). The `assert`
postcondition verifies the result is a non-element node (`Ax_ui.tag`
is `None`; `Ax_ui.node` is only `Text` or `El`). Zero/multiple
payload items and non-evaluation items (`type`/`module` declarations)
raise a located `Location.raise_errorf` — snapshot-covered.

### Implemented: `[%ax.attr key value node]`

Same registration and payload discipline. The payload is an
application spine of exactly three unlabeled expressions:

```ocaml
[%ax.attr "class" "btn" [%ax.el "button" [Ax_ui.text "Hi"] []]]
```

expands to:

```ocaml
let ax_attr_k = "class" in
let ax_attr_v = "btn" in
let ax_attr_n = [%ax.el "button" [Ax_ui.text "Hi"] []] in
assert (Ax_ui.is_el ax_attr_n);
let ax_attr_result = Ax_ui.attr ax_attr_k ax_attr_v ax_attr_n in
assert (Option.is_some (Ax_ui.tag ax_attr_result));
ax_attr_result
```

`key`/`value` must be `string`s and `node` an `Ax_ui.node` —
enforced by ordinary type checking against `Ax_ui.attr`. The
**precondition** `assert (Ax_ui.is_el ax_attr_n)` encodes
`Ax_html.attr`'s contract that `attr` on a `Text` node is a
violation; it fires before `Ax_ui.attr`'s own internal assert with a
clearer call-site location. The non-blank-key check stays delegated
to `Ax_html.attr`'s `String.trim` assert. The **postcondition**
`assert` verifies the result stayed an element. Arity ≠ 3, labeled
arguments, and non-evaluation/multi-item payloads raise a located
`Location.raise_errorf` — snapshot-covered (note: a *leading*
`~label:` argument is a parse-level syntax error, so mid-spine labels
are used in the rejection fixtures).

### Implemented: `[%html {| ... |}]`

Same `Extension.V3.declare "html"` + `Driver.register_transformation`
registration and `pstr (many __)` payload discipline, but the single
`Pstr_eval` item must be a **string literal** (`Pconst_string` —
`{| ... |}`, `{id| ... |id}`, or `"..."` all qualify). The literal is
parsed at **compile time** as a small static HTML subset and desugared
to ordinary `Ax_ui` calls — no payload expressions are evaluated:

```ocaml
[%html {|<h1 class="title" id="main">Title</h1>|}]
```

expands (shape) to:

```ocaml
let ax_html_result =
  Ax_ui.attr "id" "main"
    (Ax_ui.attr "class" "title"
       (Ax_ui.el "h1" [ Ax_ui.text "Title" ] []))
in
assert (Option.is_some (Ax_ui.tag ax_html_result));
ax_html_result
```

Grammar subset: `<tag attr="v" ...>children</tag>` with attributes in
single or double quotes applied left-to-right (render order matches
source order), `<tag ... />` self-closing elements, and text. The
entities `&amp;` `&lt;` `&gt;` `&quot;` `&apos;` `&#39;` are decoded at
expansion time so they round-trip correctly through `Ax_ui.text`'s
runtime escaping; a literal `<` in text is always markup — emit a raw
`<` only via `&lt;`. The payload must have **exactly one root node**
(element or text) since `Ax_ui.node` has no fragment form.

Rejections are located `Location.raise_errorf`s at the extension
point: non-literal payloads (`"a" ^ "b"`, `42`, multiple items, type
declarations), empty markup, multiple roots, unclosed/mismatched/
stray tags, malformed attributes, unquoted values, comments,
doctypes, and processing instructions — all snapshot-covered.

**Trade-off vs. the typed `[%ax.*]` forms:** `[%html]` is for
*static* markup — compile-time literals only, no interpolation, no
`Signal` reactivity. When payloads must be computed (`[%ax.el tag
children attrs]` takes arbitrary expressions evaluated once, in
order), the typed extensions remain the right tool; `[%html]` is the
ergonomic literal form for the common all-static case.

### Implemented: `[%ax.styled style node]`

Same `Extension.V3.declare "ax.styled"` + `Driver.register_transformation`
registration and `pstr (many __)` payload discipline: exactly one
attribute-free `Pstr_eval` item whose expression is an application
spine of exactly two unlabeled items:

```ocaml
[%ax.styled (Ax_style.class_ "btn") [%ax.el "button" [Ax_ui.text "Hi"] []]]
```

expands to:

```ocaml
let ax_styled_s = (Ax_style.class_ "btn") in
let ax_styled_n = [%ax.el "button" [Ax_ui.text "Hi"] []] in
assert (Ax_ui.is_el ax_styled_n);
let ax_styled_result = Ax_ui.with_style ax_styled_s ax_styled_n in
assert (Option.is_some (Ax_ui.tag ax_styled_result));
ax_styled_result
```

Both payloads are **real OCaml expressions** — `style` must evaluate
to an `Ax_style.t` (`Ax_style.class_`/`classes`/`style`, or any
computed `Ax_style.t`) and `node` to an `Ax_ui.node`, enforced by
ordinary type checking against `Ax_ui.with_style`'s signature; unlike
`[%html]`'s string literal, sub-expressions stay fully visible to the
typechecker and `ocamllsp`. The **precondition**
`assert (Ax_ui.is_el ax_styled_n)` encodes `with_style`'s
element-only contract (styling a `Text` node is a violation, matching
`Ax_html.attr`); the **postcondition** `assert` verifies the result
stayed an element. `with_style` appends the `class`/`style`
attribute, preserving existing attributes. Arity ≠ 2, labeled
arguments, and non-evaluation/multi-item payloads raise a located
`Location.raise_errorf` — snapshot-covered. Composes with every other
extension (`[%ax.styled s [%html {|...|}]]` is snapshot-verified).

### Remaining Stage-2 candidates (names provisional)

- `[%node| ... |]`-style structured payloads with interpolation
  holes → nested `el`/`text`/`attr` calls; holes expand to
  `Signal.map`-friendly `'a -> node` functions so `bind_with`
  re-renders on signal change (the missing dynamic counterpart to
  `[%html]`'s static literals).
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
