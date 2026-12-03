---
name: ui-navigation
description: Navigate the ax-ui repository quickly for UI tree, HTML/CSS, reactive/router, and headless testing slices. Use when working inside ~/ax-projects/ax-ui on lib/ui, test/ui, dune files, ppx_expect/QCheck tests, or jj baseline workflows.
---

# UI Navigation

## Summary
Provide a fast map of `ax-ui` files, build/test conventions, and common pitfalls so worker agents execute small slices cleanly without hunting across generic skills.

## When to Use
- Starting or executing a small slice in `lib/ui/` or `test/ui/`.
- Wiring `ax.types` or `ax.router`, or planning `ax-html`, `ax-style`, or `ax-dom`.
- Running `dune fmt`, `dune build @check`, `dune build @all @runtest`, or `jj` checks.

## Workflow
1. Inspect `lib/ui/ax_ui.mli`, `lib/ui/ax_ui.ml`, `test/ui/test_ui.ml`, and `jj status` before editing.
2. Keep `ax_ui` pure and free of `js_of_ocaml` or `wasm_of_ocaml`; reuse `ax.types` and `ax.router` instead of redefining HTTP or routing types.
3. Add `ppx_expect` inline tests inside a `(library ... (inline_tests))` stanza and `QCheck` tests using direct domain generators (never `QCheck.assume`).
4. Run `dune fmt`, `dune build @check`, `dune build @all`, and `dune runtest`, and confirm zero `*.corrected` files exist outside `_build/`.
5. Leave `jj` mutations (`just advance`, bookmarks, pushes) to explicit Architect instructions.

## Gotchas
- `ppx_expect` inline tests fail under a `(test ...)` stanza; use `(library ... (inline_tests))` with `(preprocess (pps ppx_expect))`.
- Wrap multi-line shell loops or exit-status checks in `bash -c` or a temporary script rather than relying on fish loop syntax.
- Do not invent stubs for unbuilt packages (`ax.html`, `ax.style`, `ax.dom`); keep slices scoped to the assigned task.
