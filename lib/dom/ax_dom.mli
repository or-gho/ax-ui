(** Headless DOM document shim for the [ax-ui] stack.

    A minimal, deterministic, pure-OCaml stand-in for a browser
    document: an immutable association of mount targets to
    [Ax_html.node] trees. No [js_of_ocaml], [wasm_of_ocaml], or real
    DOM — this exists so mount/update logic and rendering can be
    tested headlessly before a compiler backend is chosen. A real DOM
    adapter can implement the same contract over [document]. *)

(** An immutable headless document: a mapping from mount target
    (element id or selector string) to the mounted node tree. Later
    mounts to the same target replace the earlier tree. *)
type doc

(** [create ()] builds an empty document with no mounts.

    Postcondition: [mounted_html t (create ()) = None] for all [t]. *)
val create : unit -> doc

(** [mount target node doc] mounts [node] at [target] in [doc],
    returning the updated document. Mounting to an already-mounted
    target replaces the previous tree (update semantics); other
    targets are preserved. [target] must be non-blank.

    Precondition: [String.trim target <> ""].
    Postcondition: [mounted_html target (mount target node doc) =
    Some (Ax_html.render node)]. *)
val mount : string -> Ax_html.node -> doc -> doc

(** [mounted target doc] returns the node mounted at [target], or
    [None] when nothing is mounted there. Unlike [mounted_html] it
    returns the tree itself, so callers can inspect or transform it
    (e.g. with [update]) without round-tripping through rendered
    HTML.

    Postcondition: [mounted target doc = Some n] iff [target] is
    mounted with node [n]; [mounted_html target doc =
    Option.map Ax_html.render (mounted target doc)] by construction. *)
val mounted : string -> doc -> Ax_html.node option

(** [mounted_html target doc] returns [Some html] where [html] is
    [Ax_html.render] of the tree mounted at [target], or [None] when
    nothing is mounted there.

    Postcondition: [mounted_html target doc] is [Some _] iff [target]
    has been mounted and not replaced. *)
val mounted_html : string -> doc -> string option

(** [unmount target doc] removes the mount at [target], returning the
    updated document. Unmounting a target that is not mounted is a
    no-op. [target] must be non-blank.

    Precondition: [String.trim target <> ""].
    Postcondition: [mounted_html target (unmount target doc) = None]. *)
val unmount : string -> doc -> doc

(** [mounts doc] returns the current [(target, node)] pairs in the
    document's storage order: most recently mounted (or re-mounted)
    target first. The result is a snapshot — later [mount]/[unmount]
    calls on [doc] do not affect it.

    Postcondition: [List.length (mounts doc)] equals the number of
    distinct mounted targets. *)
val mounts : doc -> (string * Ax_html.node) list

(** [update target f doc] applies [f] to the node mounted at
    [target], returning the updated document. Mounts at other targets
    are preserved untouched. If nothing is mounted at [target], [doc]
    is returned unchanged (no-op). [target] must be non-blank.

    Precondition: [String.trim target <> ""].
    Postcondition: when [target] is mounted with node [n], the result
    mounts [f n] at [target]; when [target] is not mounted, the result
    equals [doc]. *)
val update : string -> (Ax_html.node -> Ax_html.node) -> doc -> doc
