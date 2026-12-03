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

(** [render node] serializes [node] to a canonical HTML string. Text
    escapes ampersand and angle brackets; attribute values additionally
    escape double-quote and apostrophe. Attribute names are emitted
    verbatim. Every [El] emits matched open/close tags in document
    order. *)
val render : node -> string

(** [to_buffer buf node] serializes [node] into the caller-supplied
    [Buffer.t], appending to any existing contents — it never clears or
    replaces [buf]. Escaping rules are identical to [render].

    Postcondition: [Buffer.contents buf] after the call equals its
    prior contents followed by [render node]. *)
val to_buffer : Buffer.t -> node -> unit

(** [to_response ?status node] renders [node] and wraps the HTML string
    in an [Ax_types.Response.t] via [Ax_types.Response.html]; [status]
    defaults to [Ax_types.Status.ok].

    Postcondition: the response body equals [render node] and its
    content type is [text/html; charset=utf-8]. *)
val to_response : ?status:Ax_types.Status.t -> node -> Ax_types.Response.t
