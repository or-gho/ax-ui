(** Lifecycle scope for browser-side reactive mounts, compiled with
    [js_of_ocaml].

    [Ax_dom_js_island] groups the pieces an [example]/application needs
    to manage a set of [Ax_ui.bind_with] DOM bindings plus arbitrary
    teardown callbacks (SSE streams, timers, subscriptions) under one
    disposable scope. Each scope owns its own [Ax_dom_js.doc] registry,
    so [dispose] can unmount everything it mounted without touching
    mounts owned by other scopes or the host page.

    This module contains no [js_of_ocaml] FFI itself — it orchestrates
    [Ax_ui] bindings over [Ax_dom_js.dom_backend] — but lives in
    [lib/dom_js] because its document type is the browser adapter's. *)

(** A disposable mount scope. Owns an [Ax_dom_js.doc], the
    [Ax_ui.dom_binding]s created by [mount_signal], and the cleanup
    callbacks registered with [on_dispose]. Abstract. *)
type t

(** [create ()] builds an empty scope with its own document registry.

    Postcondition: [create ()] is not disposed and owns no mounts or
    cleanups. *)
val create : unit -> t

(** [on_dispose f t] registers [f] to run during [dispose t].
    Callbacks run in LIFO order (most recently registered first),
    matching nested-resource teardown conventions.

    Precondition: [t] has not been disposed.
    Postcondition: [f] will be invoked exactly once, inside
    [dispose t], before the scope's mounts are cleared. *)
val on_dispose : (unit -> unit) -> t -> unit

(** [mount_signal ~target view s t] mounts [view (Signal.get s)] at
    [target] inside the scope's document via
    [Ax_ui.bind_with Ax_dom_js.dom_backend], and re-mounts on every
    subsequent change to [s]. The returned binding is tracked so
    [dispose t] deactivates it. [target] must be non-blank and must
    resolve to an element when the binding first mounts.

    Precondition: the scope has not been disposed,
    [String.trim target <> ""], and
    [target] resolves via [Document.querySelector].
    Postcondition: the binding is recorded and will be unbound by
    [dispose t]. *)
val mount_signal : target:string -> ('a -> Ax_ui.node) -> 'a Signal.t -> t -> unit

(** [mount_node ~target s t] is [mount_signal ~target Fun.id s t]: it
    mounts the [Ax_ui.node] produced by each change of [s] directly,
    for callers whose signal already carries a rendered node and who
    would otherwise have to pass [Fun.id] explicitly. Shares every
    contract and tracking guarantee of [mount_signal].

    Precondition: the scope has not been disposed,
    [String.trim target <> ""], and [target] resolves via
    [Document.querySelector].
    Postcondition: the binding is recorded and will be unbound by
    [dispose t]. *)
val mount_node : target:string -> Ax_ui.node Signal.t -> t -> unit

(** [dispose t] tears down the scope: marks it disposed (blocking any
    further [on_dispose]/[mount_signal] calls), unbinds every binding
    created by [mount_signal] (most-recently-created first), runs the
    [on_dispose] callbacks in LIFO order, then clears all of the
    scope's mounts via [Ax_dom_js.unmount_all]. Single-shot: calling
    [dispose] twice on the same scope raises [Assert_failure].

    Precondition: [t] has not been disposed.
    Postcondition: [t] is disposed and the scope's document has no
    remaining mounts. *)
val dispose : t -> unit
