(** Minimal scaffold for the [ax-ui] layer.

    Pure UI-layer types only: no DOM, no [js_of_ocaml], no browser
dependencies. Boundary contracts follow the paired-contracts
discipline (callee-side asserts in the implementation, invariants
documented here). *)

(** A UI value carrying a non-empty, whitespace-trimmed label. *)
type t = private string

(** The ax-ui scaffold version. *)
val version : string

(** [create s] builds a UI value from [s], trimmed of surrounding
    whitespace. [s] is a trusted internal label, not untrusted client
    input; the precondition is enforced by assertion, not validation.

    Precondition: [String.trim s <> ""].
    Postcondition: [label (create s) = String.trim s]. *)
val create : string -> t

(** [label t] returns the label carried by [t].

    Postcondition: the result is non-empty. *)
val label : t -> string

(** A pure UI node tree: literal text or an element with a tag name,
    ordered attributes, and ordered children. Contains no DOM or browser
    types; constructors are private so the tag/attribute invariants are
    only reachable through [el] and [attr]. *)
type node = private
  | Text of string
  | El of string * (string * string) list * node list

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

(** [map f node] applies [f] to each immediate child of [node], leaving
    the node's own tag, attributes, and text untouched (shallow, not
    recursive). [Text] has no children and is returned unchanged, so
    [f] is never applied to a [Text] node itself.

    Postcondition: the result has the same tag and attributes as [node]
    and exactly as many children. *)
val map : (node -> node) -> node -> node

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

(** [attrs node] returns the attribute list of [node]: [([])] for
    [Text], and the stored [(name, value)] pairs in application order
    for [El].

    Postcondition: [attrs (el t [] cs) = []], and
    [attrs (attr n v node) = attrs node @ [ (n, v) ]]. *)
val attrs : node -> (string * string) list

(** [route_label method pattern] validates [pattern] as an
    [Ax_router.Path_pattern] and, on success, returns its canonical
    display form [METHOD pattern] (e.g. [GET /users/:id]) for UI route
    listings. Returns the [Path_pattern.compile] error for invalid
    patterns — this is validation of pattern data, not an assertion.

    Postcondition: [Ok s] implies [s = Ax_types.Method.to_string method
    ^ " " ^ pattern]. *)
val route_label : Ax_types.Method.t -> string -> (string, string) result

(** [tag node] returns the tag name of an [El] node, or [None] for
    [Text].

    Postcondition: [Option.is_some (tag node)] implies the returned tag
    is non-empty (invariant established by [el]). *)
val tag : node -> string option

(** [is_el node] reports whether [node] is an [El]. Defined as
    [Option.is_some (tag node)], so it is consistent with [tag] by
    construction. *)
val is_el : node -> bool
