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

(** A row-density preset for interactive lists and controls.

    - [Compact] — tight padding, small text: dense data views.
    - [Comfortable] — default padding and text size.
    - [Spacious] — generous padding and larger text: touch targets. *)
type density =
  | Compact (** Tight rows: ["4px 8px" padding, 12px font]. *)
  | Comfortable (** Default rows: ["8px 12px" padding, 14px font]. *)
  | Spacious (** Airy rows: ["16px 24px" padding, 16px font]. *)

(** A surface preset: background, border, and elevation treatment.

    - [Card] — white surface with a hairline border and rounded
      corners: the default content container.
    - [Muted] — subdued background with a hairline border: secondary
      or inset regions.
    - [Raised] — white surface with a soft drop shadow: overlays,
      popovers, and emphasized cards. *)
type surface =
  | Card (** Bordered white card with 8px radius. *)
  | Muted (** Muted-gray fill with hairline border. *)
  | Raised (** White surface with soft shadow and 8px radius. *)

(** A semantic tone preset mapping to a text [color] declaration.

    - [Neutral] — near-black body text.
    - [Accent] — primary interactive blue.
    - [Info] — informational sky blue.
    - [Danger] — destructive/error red.
    - [Success] — confirmation green.
    - [Warning] — caution amber. *)
type tone =
  | Neutral (** [#1f2937] body text. *)
  | Accent (** [#2563eb] primary accent. *)
  | Info (** [#0284c7] informational. *)
  | Danger (** [#dc2626] destructive/error. *)
  | Success (** [#16a34a] confirmation. *)
  | Warning (** [#d97706] caution. *)

(** A corner-radius preset mapping to a [border-radius] declaration.

    - [Sharp] — square corners ([0]).
    - [Rounded] — standard 8px radius (matches [surface]'s [Card] and
      [Raised] presets and the [button] recipe).
    - [Pill] — fully rounded ends ([999px], matches [badge]). *)
type radius =
  | Sharp (** [border-radius: 0]. *)
  | Rounded (** [border-radius: 8px]. *)
  | Pill (** [border-radius: 999px]. *)

(** A font-family preset mapping to a [font-family] declaration.

    - [Sans] — system-ui stack (platform-native sans).
    - [Serif] — Georgia/Times stack.
    - [Mono] — ui-monospace/Menlo stack. *)
type font =
  | Sans (** [system-ui, -apple-system, "Segoe UI", Roboto,
               sans-serif]. *)
  | Serif (** [Georgia, "Times New Roman", serif]. *)
  | Mono (** [ui-monospace, SFMono-Regular, Menlo, Consolas,
              monospace]. *)

(** A type-scale step mapping to a [font-size] declaration on a px
    scale independent of [density]'s row metrics.

    - [Small] — 13px (dense captions/metadata).
    - [Medium] — 15px (default prose).
    - [Large] — 18px (emphasized prose). *)
type scale =
  | Small (** [font-size: 13px]. *)
  | Medium (** [font-size: 15px]. *)
  | Large (** [font-size: 18px]. *)

(** A line-height preset mapping to a unitless [line-height]
    declaration; compose with [scale] for full text styling.

    - [Tight] — 1.25 (headings/dense rows).
    - [Normal] — 1.5 (body text).
    - [Relaxed] — 1.75 (loose/long-form). *)
type line_height =
  | Tight (** [line-height: 1.25]. *)
  | Normal (** [line-height: 1.5]. *)
  | Relaxed (** [line-height: 1.75]. *)

(** [gap n] builds a spacing token on the 4px scale: a [Style] payload
    [gap: 4n px]. [n] is the number of scale steps, so [gap 2] yields
    [gap: 8px] and [gap 0] yields [gap: 0px] (explicit reset).

    Precondition: [0 <= n <= 64] (0–256px).
    Postcondition: [value (gap n) = "gap: " ^ string_of_int (4 * n)
    ^ "px"]. *)
val gap : int -> t

(** [pad n] builds a padding token on the same 4px scale as [gap]: a
    [Style] payload [padding: 4n px].

    Precondition: [0 <= n <= 64] (0–256px).
    Postcondition: [value (pad n) = "padding: " ^ string_of_int (4 * n)
    ^ "px"]. *)
val pad : int -> t

(** [density d] builds the row-density preset as a [Style] payload of
    [padding], [font-size], and [line-height] declarations. Compose
    with [combine] to layer density under a surface or tone.

    Postcondition: the payload's declaration list matches the preset
    table in the [density] type documentation. *)
val density : density -> t

(** [surface s] builds the surface preset as a [Style] payload of
    [background] (and [border]/[box-shadow]/[border-radius] where the
    preset calls for them). Compose with [combine]; later declarations
    win under CSS last-wins rules.

    Postcondition: the payload's declaration list matches the preset
    table in the [surface] type documentation. *)
val surface : surface -> t

(** [tone c] builds the semantic tone preset as a single-declaration
    [Style] payload setting [color]. Compose with [combine] to tint
    text inside a surface or density preset.

    Postcondition: [value (tone c)] is the hex color documented for
    the constructor. *)
val tone : tone -> t

(** [radius r] builds the corner-radius preset as a single-declaration
    [Style] payload setting [border-radius]. Compose with [combine]
    to override a recipe's hardcoded radius (last declaration wins).

    Postcondition: [value (radius r)] is the [border-radius] value
    documented for the constructor ([0], [8px], or [999px]). *)
val radius : radius -> t

(** [font f] builds the font-family preset as a single-declaration
    [Style] payload setting [font-family]. The stacks are
    system-native and deterministic literals.

    Postcondition: [value (font f)] is the [font-family] stack
    documented for the constructor. *)
val font : font -> t

(** [scale s] builds the type-scale preset as a single-declaration
    [Style] payload setting [font-size] (13/15/18px). Unlike
    [density], it emits no padding or line-height, so it composes
    cleanly with [line_height] and [density].

    Postcondition: [value (scale s)] is the [font-size] value
    documented for the constructor. *)
val scale : scale -> t

(** [line_height lh] builds the leading preset as a single-declaration
    [Style] payload setting a unitless [line-height]. Compose with
    [scale] and [font] via [combine] for full typography control.

    Postcondition: [value (line_height lh)] is the [line-height]
    value documented for the constructor. *)
val line_height : line_height -> t

(** [tokens decls] builds a CSS custom-property payload from ordered
    [(name, value)] pairs where every [name] is a valid custom property
    (["--"] followed by an identifier: letters, digits, [-] or [_],
    not starting with a digit). The result is a [Style] payload, so it
    flows through [stylesheet]/[hash_class] like any declaration set:
    emitted as [.<hash> { --name: value; … }], the custom properties
    inherit to descendants of the element carrying the class. This is
    the token-layer indirection: recipes and call sites can reference
    the variables with [css_var] while [tokens] (or [theme]) supplies
    the concrete values under a scope.

    Precondition: [decls] is non-empty, every name satisfies the custom
    property grammar above, and every value satisfies the [style]
    precondition.
    Postcondition: [value (tokens decls)] is the semicolon-joined
    [--name: value] list in input order. *)
val tokens : (string * string) list -> t

(** [css_var name] returns the CSS [var()] reference string for a
    custom property name, e.g. [css_var "--ax-accent"] =
    ["var(--ax-accent)"]. The result is meant to be used as a
    declaration *value* inside [style]/[add_decl] payloads so a rule
    can consume tokens defined elsewhere by [tokens] or [theme].

    Precondition: [name] satisfies the same custom-property grammar as
    [tokens].
    Postcondition: the result is ["var(" ^ name ^ ")"]. *)
val css_var : string -> string

(** A named theme preset: a complete set of [--ax-*] custom-property
    tokens plus a [color-scheme] declaration, emitted as one [Style]
    payload via [tokens] + [combine]. Apply the resulting class to a
    scope element (e.g. the page root) and reference the tokens with
    [css_var "--ax-bg"] etc. The palettes mirror the ax-ui-kit
    showcase's light/dark/warm themes so [preset@1]-style manifests
    have a canonical upstream target.

    - [Light] — cool-neutral light palette, [color-scheme: light].
    - [Dark] — slate dark palette, [color-scheme: dark].
    - [Warm] — warm-paper light palette, [color-scheme: light]. *)
type theme =
  | Light (** Cool-neutral light theme. *)
  | Dark (** Slate dark theme. *)
  | Warm (** Warm-paper light theme. *)

(** [theme t] builds the named theme's token block: eleven [--ax-*]
    custom properties ([--ax-bg], [--ax-surface], [--ax-surface-2],
    [--ax-border], [--ax-border-strong], [--ax-text], [--ax-text-muted],
    [--ax-accent], [--ax-accent-contrast], [--ax-shadow],
    [--ax-code-bg]) followed by [color-scheme]. The payload is a [Style]
    (declarations only), so [stylesheet] emits it as a hashed class rule
    and [combine] can layer it with other declaration payloads.

    Precondition: none.
    Postcondition: [attrs (theme t)] is a single [style] attribute
    whose declaration list is the token table above in the documented
    order. *)
val theme : theme -> t

(** [button ?density ?tone ()] builds a button recipe as a [Style]
    payload: inline-flex centering with an 8px gap, 1px solid border,
    8px radius, medium weight, pointer cursor, and no text selection,
    followed by the [density] preset's [padding], [font-size], and
    [line-height] declarations and the [tone] preset's
    foreground/background/border-color scheme.

    Defaults: [density = Comfortable], [tone = Accent] (filled blue
    button). [tone = Neutral] yields a transparent-background ghost
    button with a gray border; the other tones yield filled
    white-on-color buttons. The border color always equals the tone's
    background except for [Neutral], whose border is [#d1d5db].

    Precondition: none beyond the preset constructors' own.
    Postcondition: [attrs (button ...)] is a single [style] attribute
    whose declaration list is: the eleven base declarations in the
    order listed above, then the density preset's three declarations,
    in that order. *)
val button : ?density:density -> ?tone:tone -> unit -> t

(** [input ?density ?surface ()] builds a text-input recipe as a
    [Style] payload: the [surface] preset's chrome ([background],
    [border], and where applicable [box-shadow]/[border-radius]), then
    the [density] preset's [padding]/[font-size]/[line-height], then
    base layout declarations — [display: block], [width: 100%],
    [box-sizing: border-box], [color: #1f2937], and
    [border-radius: 6px] (which wins over the surface's radius under
    CSS last-wins rules).

    Defaults: [density = Comfortable], [surface = Muted] (muted fill,
    hairline border). [surface = Raised] gives the input a shadowed
    chrome; [surface = Card] a white one.

    Precondition: none beyond the preset constructors' own.
    Postcondition: [attrs (input ...)] is a single [style] attribute
    whose declaration list is: surface declarations, then density
    declarations, then the five base declarations, in that order. *)
val input : ?density:density -> ?surface:surface -> unit -> t

(** [badge ?density ?tone ()] builds a badge/pill recipe as a [Style]
    payload: inline-flex centering, 1px solid border in the tone's
    border color, fully-rounded [border-radius: 999px], semibold
    weight, slight letter-spacing, tone foreground/background, then
    the [density] preset's declarations.

    Defaults: [density = Compact] (tight 12px text), [tone = Neutral]
    (transparent background, dark text, gray border — an outlined
    badge). Chromatic tones yield filled white-on-color pills.

    Precondition: none beyond the preset constructors' own.
    Postcondition: [attrs (badge ...)] is a single [style] attribute
    whose declaration list is: the eight base declarations in the
    order listed above, then the density preset's three declarations,
    in that order. *)
val badge : ?density:density -> ?tone:tone -> unit -> t

(** [card ?surface ?pad ()] builds a content-container recipe as a
    [Style] payload: the [surface] preset's chrome declarations
    ([background], [border], and where applicable [box-shadow]/[
    border-radius]) followed by [pad]'s single [padding: 4n px]
    declaration on the 4px spacing scale. Unlike the control recipes
    it takes no [density] argument — a card should inherit the page's
    typography rather than impose a row font-size.

    Defaults: [surface = Card] (white, hairline border, 8px radius),
    [pad = 4] (16px padding on all sides).

    Precondition: [pad] satisfies the [pad] function's precondition
    ([0 <= pad <= 64]).
    Postcondition: [attrs (card ...)] is a single [style] attribute
    whose declaration list is the surface preset's declarations in
    preset order, then [padding: 4*pad px] last. *)
val card : ?surface:surface -> ?pad:int -> unit -> t

(** [alert ?tone ?density ()] builds an alert/banner recipe as a
    [Style] payload: [display: flex] with [align-items: flex-start]
    and an 8px gap (icon + text layouts), a 1px solid border and 6px
    radius in the tone's soft scheme, tone-colored text on a tinted
    background, then the [density] preset's [padding]/[font-size]/[
    line-height] declarations.

    The soft tone scheme maps each [tone] to a (text, background,
    border) triple distinct from [tone]'s filled-control colors:
    [Neutral] = (#374151, #f9fafb, #e5e7eb); [Accent] = (#1d4ed8,
    #eff6ff, #bfdbfe); [Info] = (#0369a1, #f0f9ff, #bae6fd);
    [Danger] = (#b91c1c, #fef2f2, #fecaca); [Success] = (#15803d,
    #f0fdf4, #bbf7d0); [Warning] = (#b45309, #fffbeb, #fde68a).

    Defaults: [tone = Neutral] (subtle gray banner), [density =
    Comfortable].

    Precondition: none beyond the preset constructors' own.
    Postcondition: [attrs (alert ...)] is a single [style] attribute
    whose declaration list is the seven base declarations in the order
    listed above, then the density preset's three declarations, in
    that order. *)
val alert : ?tone:tone -> ?density:density -> unit -> t
