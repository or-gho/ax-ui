(** Pure HTML node tree and rendering — the [ax-html] box.

    Defines the canonical markup representation: literal text or an
    element with a tag name, ordered attributes, and ordered children.
    No DOM, [js_of_ocaml], style, or reactive dependencies; constructors
    are private so the tag/attribute invariants are only reachable
    through [el] and [attr]. *)

(** A pure HTML node: literal text or an element with a tag name,
    ordered attributes, and ordered children. *)
type node = private
  | Text of string
  | El of string * (string * string) list * node list

(** [text s] wraps literal text [s] as a node.

    Postcondition: [match text s with Text t -> t = s | _ -> false]. *)
val text : string -> node

(** [el tag children] builds an element node with no attributes. [tag]
    is a trusted internal tag name (non-empty); full HTML tag-name
    validation is deferred to callers that own markup legality.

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

(** [set_attr name value node] sets attribute [name] to [value] on
    element [node]: every existing attribute named [name] is removed
    (including duplicates produced by repeated [attr]) and
    [(name, value)] is appended at the end. Unlike [attr] — which
    always appends and may produce duplicate names — [set_attr]
    guarantees at most one attribute per name for the names it sets.
    [name] is a trusted internal attribute name (non-blank).

    Precondition: [String.trim name <> ""] and [node] is an element
    (not [Text]). Applying [set_attr] to [Text] is a contract violation.
    Postcondition: [set_attr n v node] renders identically to
    [remove_attr n node |> attr n v] and contains exactly one attribute
    named [n]. *)
val set_attr : string -> string -> node -> node

(** [remove_attr name node] removes every attribute named [name] from
    element [node], preserving the order of the remaining attributes.
    Removing an absent name is a no-op. [name] is a trusted internal
    attribute name (non-blank).

    Precondition: [String.trim name <> ""] and [node] is an element
    (not [Text]). Applying [remove_attr] to [Text] is a contract
    violation.
    Postcondition: the result's attribute list contains no pair whose
    name equals [name], in the original relative order. *)
val remove_attr : string -> node -> node

(** [render node] serializes [node] to a canonical HTML string. Text
    escapes ampersand and angle brackets; attribute values additionally
    escape double-quote and apostrophe. Attribute names are emitted
    verbatim. Void elements ([area], [base], [br], [col], [embed],
    [hr], [img], [input], [link], [meta], [param], [source], [track],
    [wbr] — matched case-insensitively) emit only the open tag with no
    close tag and no children; giving a void element non-empty children
    is a contract violation ([Assert_failure]). All other [El] nodes
    emit matched open/close tags in document order. *)
val render : node -> string

(** [to_buffer buf node] serializes [node] into the caller-supplied
    [Buffer.t], appending to any existing contents — it never clears or
    replaces [buf]. Escaping and void-element rules are identical to
    [render].

    Precondition: no void element carries children (see [render]).
    Postcondition: [Buffer.contents buf] after the call equals its
    prior contents followed by [render node]. *)
val to_buffer : Buffer.t -> node -> unit

(** [to_response ?status node] renders [node] and wraps the HTML string
    in an [Ax_types.Response.t] via [Ax_types.Response.html]; [status]
    defaults to [Ax_types.Status.ok].

    Postcondition: the response body equals [render node] and its
    content type is [text/html; charset=utf-8]. *)
val to_response : ?status:Ax_types.Status.t -> node -> Ax_types.Response.t
