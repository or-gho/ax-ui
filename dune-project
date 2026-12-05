(lang dune 3.17)

(name ax-ui)

(generate_opam_files true)

(source
 (github or-gho/ax-ui))

(authors "or-gho <135854002+or-gho@users.noreply.github.com>")

(maintainers "or-gho <135854002+or-gho@users.noreply.github.com>")

(license Apache-2.0)

(documentation https://github.com/or-gho/ax-ui#readme)

(package
 (name ax-ui)
 (version "0.3.0~preview")
 (synopsis "Typed UI library for the ax web framework: HTML/CSS, reactive nodes, and client routing")
 (depends
  (ocaml (>= 5.5))
  (dune (>= 3.17))
  (ppx_expect :with-test)
  (qcheck-core :with-test)
  (ax (>= 0.1.0~alpha))))

(package
 (name ax-ui-ppx)
 (version "0.3.0~preview")
 (synopsis "PPX derivers and expression extensions for ax-ui")
 (depends
  (ocaml (>= 5.5))
  (dune (>= 3.17))
  (ppxlib (>= 0.39))))

(package
 (name ax-ui-dom-js)
 (version "0.3.0~preview")
 (synopsis "Browser DOM backend for ax-ui via js_of_ocaml (js and wasm targets)")
 (depends
  (ocaml (>= 5.5))
  (dune (>= 3.17))
  (ax (>= 0.1.0~alpha))
  (ax-ui (= "0.3.0~preview"))
  (js_of_ocaml (>= 6.0))))
