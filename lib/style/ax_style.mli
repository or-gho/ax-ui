(** Minimal pure styling layer for the [ax-ui] stack.

    Pure styling payloads only: class names and inline declarations.
    No DOM, CSS parser, HTML, or reactive dependencies; attaching to
    markup is the caller's job (see [Ax_ui.with_style]). Class names
    are trusted internal identifiers and style declarations are
    trusted (name, value) pairs — both are validated by assertion,
    not parsed. *)

(** A style payload: either a set of CSS class names (emitted as a
    space-separated [class] attribute) or inline CSS declarations
    (emitted as a [style] attribute). Constructors are private so the
    non-empty/whitespace-free invariants are only reachable through the
    smart constructors. *)
type t = private
  | Classes of string list
  | Style of (string * string) list

(** [class_ name] builds a single-class payload. [name] must be a
    non-empty CSS identifier without whitespace.

    Precondition: [String.trim name = name], [name <> ""], and [name]
    contains no whitespace characters.
    Postcondition: [value (class_ name) = name]. *)
val class_ : string -> t

(** [classes names] builds a multi-class payload; the attribute value
    is the names joined by single spaces in order. Every name must
    satisfy the same invariant as [class_].

    Precondition: [names] is non-empty and every element satisfies the
    [class_] precondition.
    Postcondition: [value (classes names) = String.concat " " names]. *)
val classes : string list -> t

(** [style decls] builds an inline-style payload from ordered
    [(property, value)] pairs; the attribute value joins each pair as
    [property ^ ": " ^ value] with ["; "] separators.

    Precondition: [decls] is non-empty and every property and value is
    non-empty after trimming.
    Postcondition: [value (style decls)] is the semicolon-joined
    declaration list in input order. *)
val style : (string * string) list -> t

(** [value t] returns the attribute value carried by [t]: the
    space-joined class names for [Classes], or the semicolon-joined
    declarations for [Style].

    Postcondition: the result is non-empty. *)
val value : t -> string

(** [attr_name t] returns the HTML attribute name for [t]: ["class"]
    for [Classes], ["style"] for [Style]. *)
val attr_name : t -> string

(** [canonical t] returns a deterministic, injective serialization of
    [t] used for hashing and deduplication: a kind tag followed by
    length-prefixed fields, so distinct payloads never share a
    canonical string.

    Postcondition: [canonical a = canonical b] implies [a = b]. *)
val canonical : t -> string

(** [hash_class t] returns a stable, valid CSS class name derived from
    [canonical t] via a deterministic 32-bit FNV-1a hash, formatted as
    ["ax-" ^ 8 lowercase hex digits]. Identical payloads always produce
    identical names across runs and processes. Intended for [Style]
    payloads (which have no author-chosen class name); the result is
    well-defined for [Classes] too but carries no styling meaning.

    Postcondition: the result matches [ax-] followed by eight
    hexadecimal digits and is a valid CSS identifier. *)
val hash_class : t -> string

(** [stylesheet styles] emits a CSS stylesheet for the [Style]
    payloads in [styles]: one rule per distinct payload, deduplicated
    by [canonical] form, in first-occurrence order. Each rule is
    [.<hash_class> { prop: value; … }]. [Classes] payloads contribute
    no rules — they reference author-named classes, not declarations.
    The empty list (or a list with no [Style] payloads) yields [""].

    Postcondition: the output is deterministic — the same input list
    always produces the same string. *)
val stylesheet : t list -> string
