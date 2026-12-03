(** Browser DOM adapter for the [ax-ui] stack, compiled with
    [js_of_ocaml].

    Mirrors the [Ax_dom] shim contract ([create], [mount], [unmount],
    [mounted_html], [mounts]) but operates on the real DOM: [mount]
    resolves [target] via [Document.querySelector], builds the
    [Ax_html.node] tree into live elements, and replaces the target's
    children; [unmount] clears the target's children. This library is
    the only place [js_of_ocaml] appears — the headless shim remains
    the pure-stdlib test oracle. *)

(** A browser document: a registry of mounted targets to their DOM
    elements and source [Ax_html.node] trees. Mounting to an
    already-mounted target replaces its content (update semantics).
    Abstract. *)
type doc

(** [create ()] builds an empty document registry.

    Postcondition: [mounts (create ()) = []]. *)
val create : unit -> doc

(** [mount target node doc] mounts [node] at the DOM element matching
    selector [target], replacing that element's children with the
    rendered tree. The source node is retained for [mounts] and
    [mounted_html]. [target] must be non-blank and must resolve to an
    element in the current document.

    Precondition: [String.trim target <> ""] and
    [Document.querySelector target] returns an element.
    Postcondition: [mounted_html target (mount target node doc)]
    reflects the serialized tree. *)
val mount : string -> Ax_html.node -> doc -> doc

(** [unmount target doc] clears the children of the element at
    [target] and drops its registry entry. Unmounting an unmounted
    target is a no-op. [target] must be non-blank.

    Precondition: [String.trim target <> ""].
    Postcondition: [mounted_html target (unmount target doc) = None]. *)
val unmount : string -> doc -> doc

(** [mounted_html target doc] returns [Some html] — the target
    element's serialized [innerHTML] — or [None] when nothing is
    mounted there. *)
val mounted_html : string -> doc -> string option

(** [mounts doc] returns the current [(target, node)] pairs in
    most-recently-mounted-first order, mirroring [Ax_dom.mounts]. *)
val mounts : doc -> (string * Ax_html.node) list

(** [unmount_all doc] clears the children of every mounted target and
    drops all registry entries. Page-owned target elements themselves
    are preserved; only the content this adapter mounted is removed.
    Unmounting an already-empty document is a no-op.

    Postcondition: [mounts (unmount_all doc) = []] and every previously
    mounted target's [mounted_html] is [None]. *)
val unmount_all : doc -> doc

(** Backend record for [Ax_ui.bind_with] that mounts into the real DOM
    via this adapter. The record's [mount] and [unmount] fields delegate
    to the functions above, so reactive bindings created with
    [Ax_ui.bind_with Ax_dom_js.dom_backend] update the live document
    on every signal change. *)
val dom_backend : doc Ax_ui.dom_backend
