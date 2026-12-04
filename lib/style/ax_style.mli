(** Minimal pure styling layer for the [ax-ui] stack.

    Pure styling payloads only: class names and inline declarations.
    No DOM, CSS parser, HTML, or reactive dependencies; attaching to
    markup is the caller's job (see [Ax_ui.with_style]). Class names
    are trusted internal identifiers and style declarations are
    trusted (name, value) pairs — both are validated by assertion,
    not parsed. *)

(** A style payload: either a set of CSS class names (emitted as a
    [class] attribute), inline CSS declarations (emitted as a [style]
    attribute), or both at once via [Both] (emitted as a [class]
    attribute followed by a [style] attribute). Constructors are
    private so the non-empty/whitespace-free invariants are only
    reachable through the smart constructors. *)
type t = private
  | Classes of string list
  | Style of (string * string) list
  | Both of string list * (string * string) list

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

(** [attrs t] returns every HTML attribute pair carried by [t], in
    emission order: [ [("class", names)] ] for [Classes],
    [ [("style", decls)] ] for [Style], and
    [ [("class", names); ("style", decls)] ] for [Both]. This is the
    canonical accessor for multi-attribute payloads.

    Postcondition: the result is non-empty and [List.map fst (attrs t)]
    contains no duplicates. *)
val attrs : t -> (string * string) list

(** [attr_name t] returns the first attribute name carried by [t]:
    ["class"] for [Classes] and [Both], ["style"] for [Style]. For
    multi-attribute payloads use [attrs] — this returns only the first
    pair's name. *)
val attr_name : t -> string

(** [value t] returns the first attribute value carried by [t]: the
    space-joined class names for [Classes] and [Both], or the
    semicolon-joined declarations for [Style]. For multi-attribute
    payloads use [attrs] — this returns only the first pair's value.

    Postcondition: the result is non-empty. *)
val value : t -> string

(** [combine a b] merges two style payloads into one: class names are
    unioned in order ([a]'s names first, then [b]'s, duplicates
    removed), and declaration pairs are concatenated in order
    ([a]'s pairs first, then [b]'s — so for a duplicated property the
    later [b] declaration wins under CSS last-wins rules). The result
    is [Classes] when only classes remain, [Style] when only
    declarations remain, and [Both] when both are present.

    Postcondition: [attrs (combine a b)] equals the class attribute
    (if any classes) followed by the style attribute (if any
    declarations), with the merge order described above. *)
val combine : t -> t -> t

(** [add_class name t] is [combine t (class_ name)]: appends [name] to
    the class set of [t] (deduplicated) and preserves [t]'s
    declarations. Equivalent to [combine t (class_ name)].

    Precondition: [name] satisfies the [class_] precondition.
    Postcondition: [attrs (add_class name t)] equals [attrs t] with
    [name] present in the class attribute's value. *)
val add_class : string -> t -> t

(** [add_decl prop val t] is [combine t (style [ (prop, val) ])]:
    appends the declaration [(prop, val)] after [t]'s existing
    declarations and preserves [t]'s classes. Equivalent to
    [combine t (style [ (prop, val) ])].

    Precondition: [prop] and [val] satisfy the [style] precondition.
    Postcondition: [attrs (add_decl prop val t)] equals [attrs t] with
    the new declaration last in the style attribute's value. *)
val add_decl : string -> string -> t -> t

(** [canonical t] returns a deterministic, injective serialization of
    [t] used for hashing and deduplication: a kind tag followed by
    length-prefixed fields, so distinct payloads never share a
    canonical string.

    Postcondition: [canonical a = canonical b] implies [a = b].
    Note: for [Both] the class names are part of the serialization, so
    two [Both] payloads with identical declarations but different
    classes hash differently even though their emitted CSS rule is the
    same. *)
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

(** [stylesheet styles] emits a CSS stylesheet for the declaration
    payloads in [styles] — [Style] and the declaration half of [Both];
    [Classes] payloads and the class half of [Both] contribute no
    rules (they reference author-named classes, not declarations).
    One rule per distinct payload, deduplicated by [canonical] form,
    in first-occurrence order. Each rule is
    [.<hash_class> { prop: value; … }]. The empty list (or a list with
    no declaration payloads) yields [""].

    Postcondition: the output is deterministic — the same input list
    always produces the same string. *)
val stylesheet : t list -> string
