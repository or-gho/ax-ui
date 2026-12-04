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

    Focus preservation: when [document.activeElement] is inside the
    target before the swap, the adapter captures the active element's
    [data-focus-key] (falling back to its [id]), its
    [selectionStart]/[selectionEnd] when it is an [<input>] or
    [<textarea>], and the container's [scrollTop]; after the new
    children are inserted it refocuses the matching element (located
    via a [data-focus-key=...]/[id=...] attribute selector),
    restores the selection range, and restores [scrollTop]. When
    focus is outside the target, or the active element carries
    neither attribute, nothing is captured or restored.

    Precondition: [String.trim target <> ""] and
    [Document.querySelector target] returns an element.
    Postcondition: [mounted_html target (mount target node doc)]
    reflects the serialized tree. *)
val mount : string -> Ax_html.node -> doc -> doc

(** An event listener registered by [on_data_action]; pass to
    [unlisten] to detach it. Abstract. *)
type listener

(** [on_data_action ?event_name ~root ~attr f] attaches a delegated
    event listener for [event_name] (default ["click"]) on [root].
    When an event bubbles to [root], the handler walks from
    [event.target] up through [parentElement] — stopping at [root]
    inclusive — and invokes [f value event] on the first ancestor
    (or [root] itself) carrying the normalized data attribute, where
    [value] is that attribute's string value.

    [attr] names the hook: a leading [data-] is optional, so
    ["pos"] and ["data-pos"] both match the [data-pos] attribute;
    any other bare name [n] matches [data-n]. Matching is
    nearest-first, so nested hooks resolve to the innermost carrier.
    Events whose target chain never reaches a carrier — or never
    passes through [root] — are ignored.

    Precondition: [String.trim attr <> ""].
    Postcondition: the returned [listener] is live until [unlisten]
    is called on it. *)
val on_data_action
  :  ?event_name:string
  -> root:Js_of_ocaml.Dom_html.element Js_of_ocaml.Js.t
  -> attr:string
  -> (string -> Js_of_ocaml.Dom_html.event Js_of_ocaml.Js.t -> unit)
  -> listener

(** [unlisten l] detaches a listener returned by [on_data_action].
    Removing an already-removed or stale listener is a harmless
    no-op (the DOM ignores unknown listener ids). *)
val unlisten : listener -> unit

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
