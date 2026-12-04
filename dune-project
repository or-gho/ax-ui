(lang dune 3.17)

(name ax-ui)

(generate_opam_files true)

(package
 (name ax-ui)
 (depends
  (ocaml (>= 5.5))
  (dune (>= 3.17))
  (ppx_expect :with-test)
  (qcheck-core :with-test)
  (ax (= dev))))

(package
 (name ax-ui-ppx)
 (synopsis "PPX derivers and expression extensions for ax-ui")
 (depends
  (ocaml (>= 5.5))
  (dune (>= 3.17))
  (ppxlib (>= 0.39))))
