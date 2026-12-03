(** Browser history/path adapter for the [ax-ui] stack, compiled with
    [js_of_ocaml].

    Provides minimal [window.history] / [window.location] helpers for
    client-side routing. This module is the only place in [lib/dom_js]
    that touches the History API; [ax-ui] remains free of browser
    dependencies. *)

(** [current_path ()] returns the current request target as an OCaml
    string: [window.location.pathname] followed by [search] and [hash]
    when present (e.g. ["/users/9?tab=info#top"]). [search] and [hash]
    are empty strings when absent, so no stray separators appear.

    Postcondition: the result is non-empty and begins with [/]. *)
val current_path : unit -> string

(** [push_path path] pushes [path] onto the browser history stack via
    [history.pushState] without reloading the page. [path] must be a
    non-empty absolute path beginning with [/] (e.g. ["/users/9"]).

    Precondition: [path <> ""] and [path.[0] = '/'].
    Postcondition: [current_path () = path] (modulo trailing-slash
    normalization by the browser). *)
val push_path : string -> unit

(** [on_popstate f] registers [f] to be called with the updated
    [current_path ()] whenever the browser fires a [popstate] event
    (back/forward navigation). The listener is attached to [window] in
    the bubbling phase; there is no removal API — the listener lives as
    long as the page.

    Postcondition: after registration, browser back/forward navigation
    invokes [f] with the new [window.location.pathname]. *)
val on_popstate : (string -> unit) -> unit

(** [split_path s] splits a path-plus-optional-[?query]/[#hash] string
    into [(pathname, suffix)]. [pathname] is the prefix up to the first
    [?] or [#] (or all of [s] when neither occurs); [suffix] is the
    remainder including its leading [?] or [#], or [""] when absent.
    Inverse of concatenation: [pathname ^ suffix = s].

    Postcondition: [fst (split_path s)] contains no [?] or [#], and
    [snd (split_path s)] is either [""] or begins with [?] or [#]. *)
val split_path : string -> string * string
