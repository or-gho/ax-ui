(** Browser history/path adapter for the [ax-ui] stack, compiled with
    [js_of_ocaml].

    Provides minimal [window.history] / [window.location] helpers for
    client-side routing. This module is the only place in [lib/dom_js]
    that touches the History API; [ax-ui] remains free of browser
    dependencies. *)

(** [current_path ()] returns the current [window.location.pathname]
    as an OCaml string (e.g. ["/users/9"]). *)
val current_path : unit -> string

(** [push_path path] pushes [path] onto the browser history stack via
    [history.pushState] without reloading the page. [path] must be a
    non-empty absolute path beginning with [/] (e.g. ["/users/9"]).

    Precondition: [path <> ""] and [path.[0] = '/'].
    Postcondition: [current_path () = path] (modulo trailing-slash
    normalization by the browser). *)
val push_path : string -> unit
