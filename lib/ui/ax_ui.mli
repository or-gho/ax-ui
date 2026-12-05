(** Minimal scaffold for the [ax-ui] layer.

    Pure UI-layer types only: no DOM, no [js_of_ocaml], no browser
dependencies. Boundary contracts follow the paired-contracts
discipline (callee-side asserts in the implementation, invariants
documented here). *)

(** A UI value carrying a non-empty, whitespace-trimmed label. *)
type t = private string

(** The ax-ui package version, kept in sync with the [ax-ui] opam
    package version declared in [dune-project]. *)
val version : string

(** Elm-style Model-View-Update runtime over [Signal.t], re-exported
    from [Ax_ui_mvu] — see that module for the full contract. *)
module Mvu : module type of Ax_ui_mvu

(** [create s] builds a UI value from [s], trimmed of surrounding
    whitespace. [s] is a trusted internal label, not untrusted client
    input; the precondition is enforced by assertion, not validation.

    Precondition: [String.trim s <> ""].
    Postcondition: [label (create s) = String.trim s]. *)
val create : string -> t

(** [label t] returns the label carried by [t].

    Postcondition: the result is non-empty. *)
val label : t -> string

(** A pure UI node tree, owned by the [ax-html] layer: literal text or
    an element with a tag name, ordered attributes, and ordered
    children. Constructors are private to [Ax_html]; this layer adds
    UI-side traversals and delegates construction/rendering. *)
type node = Ax_html.node

(** [text s] wraps literal text [s] as a node.

    Postcondition: [match text s with Text t -> t = s | _ -> false]. *)
val text : string -> node

(** [el tag children] builds an element node with no attributes. [tag] is
    a trusted internal tag name (non-empty); full tag-name validation is
    deferred to the ax-html layer, which owns markup legality.

    Precondition: [String.length tag > 0].
    Postcondition: the result is [El (tag, [], children)]. *)
val el : string -> node list -> node

(** [attr name value node] appends attribute [(name, value)] to element
    [node], preserving application order. [name] is a trusted internal
    attribute name (non-blank); value escaping happens in [render].

    Precondition: [String.trim name <> ""] and [node] is an element
    (not [Text]). Applying [attr] to [Text] is a contract violation.
    Postcondition: the result is an [El] whose attribute list ends with
    [(name, value)]. *)
val attr : string -> string -> node -> node

(** [set_attr name value node] delegates to [Ax_html.set_attr]: sets
    attribute [name] to [value] on element [node], removing any
    existing attributes of that name (including duplicates) and
    appending [(name, value)] at the end. [node] must be an element
    (not [Text]).

    Precondition: [String.trim name <> ""].
    Postcondition: the result contains exactly one attribute named
    [name], with value [value], at the end of the attribute list. *)
val set_attr : string -> string -> node -> node

(** [remove_attr name node] delegates to [Ax_html.remove_attr]: removes
    every attribute named [name] from element [node], preserving the
    order of the remaining attributes. Removing an absent name is a
    no-op. [node] must be an element (not [Text]).

    Precondition: [String.trim name <> ""].
    Postcondition: the result's attribute list contains no pair whose
    name equals [name]. *)
val remove_attr : string -> node -> node

(** [render node] serializes [node] to a canonical HTML string. Text
    escapes ampersand, angle brackets; attribute values additionally
    escape double-quote and apostrophe. Attribute names are emitted
    verbatim (validation deferred to ax-html). Every [El] emits matched
    open/close tags in document order. *)
val render : node -> string

(** [children node] returns the child nodes of [node]: the empty list
    for [Text], the ordered children for [El].

    Postcondition: [children (el t a cs) = cs] and
    [children (text s) = []]. Total function; the result is always a
    (possibly empty) list, so no assertion is needed. *)
val children : node -> node list

(** [leaves node] returns every leaf of [node]'s tree in pre-order —
    the [Text] nodes and childless [El] nodes, left to right. A leaf
    is any node whose [children] is empty, so a lone [Text] or an [El]
    with no children yields a singleton list. Complements [children]
    (one level) and [inner_text] (text content only).

    Postcondition: [leaves node] contains exactly the nodes [n] in the
    pre-order traversal of [node] for which [children n = []], in
    that same order; every element of the result satisfies
    [children n = []]. *)
val leaves : node -> node list

(** [set_children cs node] replaces the child list of [node] with [cs],
    preserving the element's tag and attributes (in application
    order). [Text] nodes have no children and are returned unchanged.
    This is the write-side counterpart of [children]; for per-child
    transforms use [map] or [map_deep] instead.

    Postcondition: for an [El], [children (set_children cs node) = cs]
    and [tag]/[attrs] are preserved; for [Text], the result equals
    [node]. *)
val set_children : node list -> node -> node

(** [map_children f node] applies [f] to the entire child list of
    [node] — [f] receives all children at once and returns the new
    list, so it may reorder, filter, duplicate, or replace children
    wholesale. Tag and attributes are preserved; [Text] nodes have no
    children and are returned unchanged without invoking [f].

    Postcondition: for an [El], [children (map_children f node) =
    f (children node)] with tag/attrs preserved; for [Text], the
    result equals [node] and [f] is never called. Distinct from
    [map], which applies a per-child function preserving count and
    order. *)
val map_children : (node list -> node list) -> node -> node

(** [map f node] applies [f] to each immediate child of [node], leaving
    the node's own tag, attributes, and text untouched (shallow, not
    recursive). [Text] has no children and is returned unchanged, so
    [f] is never applied to a [Text] node itself.

    Postcondition: the result has the same tag and attributes as [node]
    and exactly as many children. *)
val map : (node -> node) -> node -> node

(** [map_deep f node] applies [f] to every node in the tree,
    bottom-up: children are transformed first, the element is rebuilt
    with its tag and attributes preserved, and [f] is then applied to
    the rebuilt node itself (post-order). Unlike [map] — which is
    shallow and never applies [f] to [node] itself — [map_deep]
    reaches every descendant and the root.

    Postcondition: [map_deep f node] equals folding the rebuild-and-[f]
    step over the tree in post-order; every node's tag and attributes
    are preserved unless [f] changes them. *)
val map_deep : (node -> node) -> node -> node

(** [mapi_deep f node] is the index-aware analogue of [map_deep]: [f]
    receives [idx], the node's 0-based position in pre-order document
    order (root is [0], then children left to right), and the node
    itself. Like [map_deep], children are transformed first and [f] is
    applied bottom-up to each rebuilt node — the index reflects where
    the node sits in the original tree, not the order [f] runs in.

    Postcondition: [f] is invoked exactly once per node; the indices
    passed to [f] are precisely [0] through [n-1] where [n] is the
    total node count, assigned in pre-order document order. *)
val mapi_deep : (int -> node -> node) -> node -> node

(** [filter_map_deep f node] is the deep pruning analogue of
    [List.filter_map]: [f] is applied to every node in post-order
    (children first, like [map_deep]) and returns [Some n] to keep the
    (possibly transformed) node or [None] to remove it. Because [f]
    runs bottom-up, descendants are pruned and transformed before the
    removal decision, so [f] sees each node's final subtree. A removed
    node discards its whole subtree.

    Element children are filtered in order; tag and attributes are
    preserved on kept elements. The root is never removed: if [f]
    returns [None] for the root, the original [node] is returned
    unchanged.

    Postcondition: [f] is invoked exactly once per original node; the
    result contains exactly the kept nodes in original order. *)
val filter_map_deep : (node -> node option) -> node -> node

(** [iter f node] applies [f] to [node] and every descendant in
    pre-order (parent before children, left to right), then returns
    [()]. Deep traversal; unlike [map] it does not rebuild the tree.

    Postcondition: [f] is invoked exactly once per node in the tree,
    in pre-order. *)
val iter : (node -> unit) -> node -> unit

(** [fold f acc node] folds [f] over [node] and every descendant in
    pre-order, starting from [acc]. [f] receives the accumulator first
    and the node second. Deep traversal; the accumulator type is
    unconstrained.

    Postcondition: the result equals folding [f] over the pre-order
    node sequence with initial value [acc]. *)
val fold : ('a -> node -> 'a) -> 'a -> node -> 'a

(** [fold_deep f acc node] is the post-order counterpart of [fold]:
    children are folded first (left to right), then [f] is applied to
    the node itself. Where [fold] visits a parent before its
    descendants, [fold_deep] visits every descendant before its
    parent, so the accumulator can aggregate bottom-up (e.g. subtree
    sizes) — useful when a node's contribution depends on its
    children's results.

    Postcondition: [f] is invoked exactly once per node; the sequence
    of nodes passed to [f] is the post-order traversal of [node]
    (children left to right, then the node), and the result equals
    folding [f] over that sequence with initial value [acc]. *)
val fold_deep : ('a -> node -> 'a) -> 'a -> node -> 'a

(** [exists p node] reports whether any node in the tree satisfies [p],
    searching in pre-order and stopping at the first match.

    Postcondition: [exists p node = true] iff some node [n] in the
    pre-order traversal satisfies [p n]. *)
val exists : (node -> bool) -> node -> bool

(** [find p node] returns the first node in pre-order satisfying [p],
    or [None] if no node does.

    Postcondition: [find p node = Some n] implies [p n] holds and [n]
    precedes every other satisfying node in pre-order; [None] means no
    node satisfies [p]. *)
val find : (node -> bool) -> node -> node option

(** [find_all p node] returns every node in the tree satisfying [p],
    in pre-order (parent before children, left to right) — the
    multi-match analogue of [find]. Unlike [find] it does not stop at
    the first match, so matches inside a matched node's subtree are
    also included.

    Postcondition: [find_all p node] equals the list of nodes [n] in
    the pre-order traversal of [node] for which [p n] holds, in that
    same order. The empty list means no node satisfies [p]. *)
val find_all : (node -> bool) -> node -> node list

(** [count p node] returns the number of nodes in [node]'s tree
    satisfying [p] — the scalar analogue of [find_all]'s length, and
    the counting counterpart of [exists]. Counts every node in the
    pre-order traversal, including matches nested inside other
    matches' subtrees.

    Postcondition: [count p node = List.length (find_all p node)]
    and [count p node >= 0] always. *)
val count : (node -> bool) -> node -> int

(** [find_map f node] applies [f] to each node in pre-order and returns
    the value of the first application yielding [Some v], or [None] if
    every application yields [None] — the mapped-value analogue of
    [find], mirroring [List.find_map]. [f] is invoked on a node before
    its children, so the first [Some] in pre-order wins; siblings are
    searched left to right.

    Postcondition: [find_map f node = Some v] implies [f n = Some v]
    for the first node [n] in pre-order with [f n <> None]; [None]
    means [f] returned [None] for every node. *)
val find_map : (node -> 'a option) -> node -> 'a option

(** [attrs node] returns the attribute list of [node]: [([])] for
    [Text], and the stored [(name, value)] pairs in application order
    for [El].

    Postcondition: [attrs (el t [] cs) = []], and
    [attrs (attr n v node) = attrs node @ [ (n, v) ]]. *)
val attrs : node -> (string * string) list

(** [get_attr name node] returns the value of the first attribute
    named [name] on [node], or [None] when absent — [Some] for
    elements carrying the attribute, always [None] for [Text]. When
    duplicate names exist (only reachable via repeated [attr] calls,
    since [set_attr] deduplicates), the first occurrence in
    application order wins, mirroring DOM [getAttribute].

    Postcondition: [get_attr n node = Some v] implies
    [(n, v) <: attrs node] and no earlier pair in [attrs node] is
    named [n]; [None] means no attribute is named [n]. *)
val get_attr : string -> node -> string option

(** [has_class name node] reports whether any of [node]'s [class]
    attribute values contains the token [name] — the read-side
    counterpart of [with_style]/[attr "class" ...]. Because [attr]
    appends rather than merges, a node can carry several [class]
    pairs (e.g. a base class plus a [with_style] layer); a token match
    in ANY of them returns [true]. Each value is split on ASCII
    spaces into tokens (empty tokens from repeated spaces are
    ignored); [name] containing a space can never match.

    Postcondition: [has_class name node = true] implies some
    [("class", cls)] pair in [attrs node] has [name] among [cls]'s
    space-separated tokens; [false] covers [Text] nodes, a missing
    [class] attribute, and non-member names — all total, no failure
    cases. *)
val has_class : string -> node -> bool

(** [classes_of node] returns every class token on [node] as a list —
    the enumeration counterpart of [has_class]'s membership test,
    mirroring DOM [classList] iteration. Tokens are collected from
    ALL [class] attribute pairs (a node can carry several when
    attributes were appended or layered via [with_style]), split on
    ASCII spaces with empty tokens dropped, deduplicated, and
    returned in first-occurrence order.

    Postcondition: [classes_of node] contains no duplicates, and
    [has_class name node = true] iff [name] occurs in
    [classes_of node] — for every [name], including names containing
    spaces (which never match either way). The empty list covers
    [Text] nodes and nodes with no [class] attribute. *)
val classes_of : node -> string list

(** [add_class name node] adds the class token [name] to [node]'s
    [class] attribute — the write-side counterpart of [has_class] and
    [classes_of], for conditional styling. [name] must be a single
    non-empty token without spaces (asserted). All existing class
    tokens are preserved in order and the result carries exactly one
    merged [class] attribute, since duplicate [class] pairs would be
    first-wins dead weight in rendered HTML. [Text] nodes and nodes
    already carrying [name] are returned unchanged.

    Postcondition: for an [El], [classes_of (add_class name node) =
    classes_of node @ [name]] when [name] was absent (appended
    last), and the result equals [node] when [name] was already
    present or [node] is [Text]. *)
val add_class : string -> node -> node

(** [remove_class name node] removes the class token [name] from
    [node]'s [class] attribute — the removal counterpart of
    [add_class]. [name] must be a single non-empty token without
    spaces (asserted, same precondition as [add_class]). All other
    class tokens are preserved in order and the result carries at
    most one merged [class] attribute; when no tokens remain the
    [class] attribute is dropped entirely via [remove_attr] (no
    empty [class=""] left behind). [Text] nodes and nodes not
    carrying [name] are returned unchanged.

    Postcondition: for an [El] carrying [name], [classes_of
    (remove_class name node) = List.filter ((<>) name)
    (classes_of node)]; when that list is empty the result has no
    [class] attribute at all ([get_attr "class" _ = None]); when
    [name] was absent or [node] is [Text], the result equals
    [node]. *)
val remove_class : string -> node -> node

(** [toggle_class name node] flips the membership of the class token
    [name] on [node] — the [classList.toggle] analogue. [name] must
    be a single non-empty token without spaces (asserted, same
    precondition as [add_class] and [remove_class]). Delegates to
    [remove_class name node] when [name] is present and to
    [add_class name node] otherwise, so all merge, cleanup, and
    [Text]-passthrough semantics of those helpers apply unchanged.

    Postcondition: [has_class name (toggle_class name node) =
    not (has_class name node)]; [classes_of
    (toggle_class name node)] equals [classes_of node] with [name]
    appended last (when added) or removed (when present); [Text]
    nodes are returned unchanged. *)
val toggle_class : string -> node -> node

(** [route_label method pattern] validates [pattern] as an
    [Ax_router.Path_pattern] and, on success, returns its canonical
    display form [METHOD pattern] (e.g. [GET /users/:id]) for UI route
    listings. Returns the [Path_pattern.compile] error for invalid
    patterns — this is validation of pattern data, not an assertion.

    Postcondition: [Ok s] implies [s = Ax_types.Method.to_string method
    ^ " " ^ pattern]. *)
val route_label : Ax_types.Method.t -> string -> (string, string) result

(** [format_routes routes] validates each [(method, pattern)] pair in
    [routes] via [route_label] and, if all are valid, returns [Ok] with
    the labels joined by newlines in input order. Returns [Error] with
    the first [Path_pattern.compile] error encountered; validation
    stops at the first invalid route. The empty list yields [Ok ""].

    Postcondition: [Ok s] implies [s] is the newline-joined sequence of
    [route_label] outputs for every pair in [routes]. *)
val format_routes : (Ax_types.Method.t * string) list -> (string, string) result

(** The result of a route-table lookup: the matched value with its
    extracted path parameters, no match, or a method mismatch listing
    the methods registered for the same path. *)
type 'a route_result =
  | Matched of 'a * Ax_router.Params.t
  | No_route
  | Method_not_allowed of Ax_types.Method.t list

(** An immutable route table built from [(method, pattern, value)]
    entries via [Ax_router.Simple]; abstract. *)
type 'a routes

(** [routes entries] builds a route table, registering each
    [(method, pattern, value)] triple in order via
    [Ax_router.Simple.add]. Returns [Error] with the first registration
    error (invalid pattern or duplicate method+pattern pair).

    Postcondition: [Ok t] implies every entry was accepted by
    [Ax_router.Simple.add]. *)
val routes : (Ax_types.Method.t * string * 'a) list -> ('a routes, string) result

(** [route_lookup tbl meth path] looks up [meth path] in [tbl],
    returning [Matched] with the value and extracted params,
    [No_route], or [Method_not_allowed] with the registered methods.

    Postcondition: [Matched (v, ps)] implies the route for [meth]
    matched [path] yielding params [ps]. *)
val route_lookup : 'a routes -> Ax_types.Method.t -> string -> 'a route_result

(** [pp_route_result ?pp_value fmt r] pretty-prints an
    ['a route_result] for diagnostics and snapshot tests.
    [Matched (v, params)] prints [Matched (<v>, <params>)] where
    [<v>] goes through [pp_value] (default: the literal [<value>],
    since 'a is opaque) and [<params>] through
    [Ax_router.Params.pp]; [No_route] and
    [Method_not_allowed ms] print their constructors with the
    registered methods via [Ax_types.Method.pp]. Deterministic and
    single-line — safe for [%expect] snapshots via
    [Format.asprintf]-style capture or [Buffer].

    Postcondition: the output names the constructor of [r] and, for
    [Matched], includes every param name/value pair. *)
val pp_route_result
  :  ?pp_value:(Format.formatter -> 'a -> unit)
  -> Format.formatter
  -> 'a route_result
  -> unit

(** [route_result_to_debug_string ?pp_value r] is
    [pp_route_result] rendered to a [string] via an internal
    formatter. [pp_value] maps the matched value to its printed
    form (default: the literal [<value>]). *)
val route_result_to_debug_string : ?pp_value:('a -> string) -> 'a route_result -> string

(** [tag node] returns the tag name of an [El] node, or [None] for
    [Text].

    Postcondition: [Option.is_some (tag node)] implies the returned tag
    is non-empty (invariant established by [el]). *)
val tag : node -> string option

(** [is_el node] reports whether [node] is an [El]. Defined as
    [Option.is_some (tag node)], so it is consistent with [tag] by
    construction. *)
val is_el : node -> bool

(** [text_of node] returns the string payload of a [Text] node, or
    [None] for [El] — the text-payload counterpart of [tag] (which
    returns [Some] only for [El]).

    Postcondition: [text_of (text s) = Some s] and
    [text_of (el t a cs) = None]. *)
val text_of : node -> string option

(** [inner_text node] returns the concatenation of every [Text]
    payload in [node]'s tree, in document order (pre-order, left to
    right) — the DOM [textContent]-style projection, without markup or
    escaping. [El] tags and attributes contribute nothing.

    Postcondition: [inner_text node] equals [String.concat "" ss]
    where [ss] is the list of text payloads encountered by the
    pre-order traversal of [node]; in particular
    [inner_text (text s) = s] and [inner_text (el t a []) = ""]. *)
val inner_text : node -> string

(** [inner_html node] returns the rendered markup of [node]'s content
    without the node's own wrapper — the DOM [innerHTML]-style
    projection. For an [El], it is the concatenation of [render] over
    its children (tags, attributes, and escaping all preserved); for
    a [Text] node it is [render node] itself, i.e. the escaped payload.

    Postcondition: [inner_html (el t a cs) = String.concat ""
    (List.map render cs)]; [inner_html (text s) = render (text s)].
    Contrast with [render], which includes the element's own tags and
    attributes. *)
val inner_html : node -> string

(** [depth node] returns the height of [node]'s tree measured in
    nodes: [1] for a lone [Text] or childless [El], and
    [1 + max (depth child)] for an [El] with children — i.e. the
    length of the longest root-to-leaf path in nodes.

    Postcondition: [depth (text s) = 1];
    [depth (el t a []) = 1];
    [depth (el t a cs) = 1 + List.fold_left max 0 (List.map depth cs)].
    Total function; [depth node >= 1] always. *)
val depth : node -> int

(** [size node] returns the total number of nodes in [node]'s tree,
    counting every [El] and [Text] node exactly once.

    Postcondition: [size (text _) = 1];
    [size (el _ _ []) = 1];
    [size (el _ _ cs) = 1 + List.fold_left (+) 0 (List.map size cs)].
    Total function; [size node >= 1] always. *)
val size : node -> int

(** [with_style style node] attaches the [Ax_style] payload [style] to
    element [node] as its corresponding attribute(s) — [class] and/or
    [style] per [Ax_style.attrs] — preserving attribute application
    order (class first, then style for [Ax_style.Both] payloads).
    [node] must be an element (not [Text]).

    Postcondition: [attrs (with_style s node) = attrs node @
    Ax_style.attrs s]. *)
val with_style : Ax_style.t -> node -> node

(** [render_styled_page ?status ~styles node] renders [node] as an
    [Ax_types.Response.t] via [Ax_html.to_response], injecting a
    [<style>] element when [Ax_style.stylesheet styles] is non-empty.
    In that case the page becomes
    [<div><style>CSS</style>node</div>]; when the stylesheet is empty
    (empty [styles] or only [Classes] payloads), [node] is rendered
    directly with no wrapper. [status] defaults to
    [Ax_types.Status.ok].

    Postcondition: the response body equals [render page] where [page]
    is the wrapped or direct node described above. *)
val render_styled_page
  :  ?status:Ax_types.Status.t
  -> styles:Ax_style.t list
  -> node
  -> Ax_types.Response.t

(** [route_response ?status ?styles ~view ~fallback result] maps an
    ['a route_result] to an [Ax_types.Response.t] via
    [render_styled_page]. [result] is last so
    [Signal.get (Client_router.current r) |> Ax_ui.route_response
    ~view ~fallback] pipes cleanly.

    - [Matched (value, params)]: renders [view value params] with
      [status] (default [Ax_types.Status.ok]).
    - [No_route]: renders [fallback result] with
      [Ax_types.Status.not_found].
    - [Method_not_allowed allowed]: renders [fallback result] with
      [Ax_types.Status.method_not_allowed].

    [fallback] is invoked only for non-[Matched] results; giving it the
    whole [route_result] lets callers distinguish [No_route] from
    [Method_not_allowed]. [styles] is forwarded to [render_styled_page]
    (default [[]]).

    Postcondition: [Response.status_code] of the result is [200] for
    [Matched] (or [status] when given), [404] for [No_route], and [405]
    for [Method_not_allowed]. *)
val route_response
  :  ?status:Ax_types.Status.t
  -> ?styles:Ax_style.t list
  -> view:('a -> Ax_router.Params.t -> node)
  -> fallback:('a route_result -> node)
  -> 'a route_result
  -> Ax_types.Response.t

(** A handle returned by [bind_dom] or [bind_with] controlling whether
    signal changes still re-mount. Abstract. *)
type dom_binding

(** A backend record describing how to mount and unmount a [node] at a
    CSS selector [target] inside a document type ['doc]. The record is
    intentionally minimal so the same reactive binding logic can drive
    the headless [Ax_dom] shim, the [js_of_ocaml] browser adapter, or a
    custom/test backend without [Ax_ui] depending on any backend
    library.

    [mount target node doc] must replace the target's content with the
    rendered [node] and return the updated document.
    [unmount target doc] must clear the target's content and return the
    updated document. *)
type 'doc dom_backend =
  { mount : string -> node -> 'doc -> 'doc
  ; unmount : string -> 'doc -> 'doc
  }

(** The default backend backed by the headless [Ax_dom] shim. *)
val dom_backend : Ax_dom.doc dom_backend

(** [bind_with backend target view s doc] is the backend-agnostic
    version of [bind_dom]: it performs an initial mount of
    [view (Signal.get s)] at [target] using [backend.mount], then
    subscribes so every subsequent change to [s] re-mounts the
    re-rendered node. There is no unsubscribe — the binding lives as
    long as [s] does.

    Precondition: [String.trim target <> ""].
    Postcondition: immediately after the call, the backend's mount
    function has been invoked with [target], [view (Signal.get s)], and
    the document held by [doc]. *)
val bind_with
  :  'doc dom_backend
  -> string
  -> ('a -> node)
  -> 'a Signal.t
  -> 'doc ref
  -> dom_binding

(** [bind_dom target view s doc] performs an initial mount of
    [view (Signal.get s)] at [target] in the [Ax_dom.doc] held by the
    reference [doc], then subscribes so every subsequent change to [s]
    (via [Signal.set]/[Signal.update]/[Signal.dispatch]) re-mounts the
    re-rendered node at the same target. This is the reactive bridge
    between [Signal] state and the [Ax_dom] shim; there is no
    unsubscribe — the binding lives as long as [s] does.

    Precondition: [String.trim target <> ""].
    Postcondition: immediately after the call,
    [Ax_dom.mounted_html target !doc = Some (render (view
    (Signal.get s)))] (when [view]/[render] are pure). *)
val bind_dom : string -> ('a -> node) -> 'a Signal.t -> Ax_dom.doc ref -> dom_binding

(** [unbind b] deactivates binding [b]: future signal changes no longer
    re-mount, but the already-mounted tree stays in the doc. Idempotent
    — calling it twice (or on an already-inactive binding) is a no-op.
    The underlying [Signal] listener remains registered (it becomes a
    no-op thunk) since [Signal.subscribe] has no removal; this is a
    deliberate minimal-teardown trade-off.

    Postcondition: after [unbind b], further [Signal.set]/[update] on
    the bound signal leaves [Ax_dom.mounted_html] unchanged. *)
val unbind : dom_binding -> unit
