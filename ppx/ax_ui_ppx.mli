(** Build-time PPX plugin for [ax-ui].

    Registers three type derivers via [Ppxlib.Deriving.add] with
    [Ppxlib.Deriving.Generator.V2.make_noarg] generators (both structure and
    signature contexts).

    [ax_query] — the [ax.query] query-string helper. Applying
    [[@@deriving ax_query]] to a record type whose fields are all [string] or
    [string option] generates:

    {[ val of_query_pairs : (string * string) list -> t ]}

    Semantics: the first pair matching a key wins (duplicate keys are ignored
    after the first occurrence), values are used verbatim with no
    percent-decoding, unknown keys are ignored, and a missing key for a
    required [string] field raises [Invalid_argument]. Optional
    [string option] fields yield [None] when the key is absent.

    [ax_sse] — the [ax.sse] server-sent-events helper. Applying
    [[@@deriving ax_sse]] to a record describing an SSE payload, or to
    a non-empty variant, generates a matched encode/decode pair:

    {[ val to_sse_event : t -> Ax_types.Sse.event
       val of_sse_event : Ax_types.Sse.event -> t ]}

    Record contract: a required [data : string] field is mandatory;
    [event] and [id] accept [string] (passed as [~event]/[~id], always
    present) or [string option] (passed as [?event]/[?id], forwarded
    verbatim); [retry_ms] accepts [int] or [int option] likewise.

    Variant contract: each constructor maps to one SSE event — the
    constructor name lowercased via [String.lowercase_ascii] becomes
    the [event] field, a single [string] payload becomes [data], and a
    payload-free constructor emits [data:""]. Constructors with other
    payload shapes (non-[string], tuples, inline records) are rejected
    with a located error at the constructor.

    Decoder contract: [of_sse_event] inverts [to_sse_event]. For
    records, [data] maps to the required [data] field; [event], [id],
    and [retry_ms] feed the corresponding fields — a non-option field
    ([string]/[int]) requires the SSE field to be present and raises
    [Invalid_argument "ax_sse: missing required SSE field \"<name>\""]
    otherwise, while [string option]/[int option] fields pass through
    verbatim. For variants, the event name — [e.event], or ["message"]
    when absent per the SSE spec — selects the constructor by its
    lowercased name; an unmatched name raises [Invalid_argument
    "ax_sse: unknown SSE event \"<name>\""]. Round-trip note: variant
    decode is lossy for constant constructors (incoming [data] is
    discarded) and for events carrying [id]/[retry_ms] (the variant
    encoder never emits them).

    Other field names, invalid payload shapes, empty records/variants,
    non-record/non-variant kinds, type parameters, and multi-declaration
    groups are rejected with a located error.

    The generated body delegates to the [Ax_types.Sse.event] smart
    constructor, preserving its airlocks: CR, LF, or NUL in [event]/[id], and
    negative [retry_ms], raise [Invalid_argument] before any event is
    produced. A paired [assert] postcondition checks that the stored [data]
    round-trips verbatim.

    [ax_routes] — the [ax.routes] client route-table helper. Applying
    [[@@deriving ax_routes]] to a non-empty variant whose constructors all
    carry a [string * string] payload — [(method name, path pattern)] —
    generates:

    {[ val to_entry : t -> (Ax_types.Method.t * string * t)
       val route_label : t -> (string, string) result ]}

    [to_entry] converts the payload's method name via
    [Ax_types.Method.of_string] and returns the constructor itself as the
    route-table value, so [(method, pattern, route)] triples feed directly
    into [Ax_ui.routes] and [Ax_ui.route_lookup] yields the typed route
    constructor on [Matched]. A paired [assert] postcondition verifies the
    payload identity is preserved. [route_label] delegates to
    [Ax_ui.route_label], preserving pattern validation.

    Rejected inputs raise located errors: non-variant kinds, empty variants,
    constructors without exactly a [string * string] payload, type
    parameters, and multi-declaration groups.

    Stage 2 — [%%ax.el] expression extension. Registered via
    [Ppxlib.Extension.V3.declare] + [Driver.register_transformation]
    ([Context_free.Rule.extension]). The payload is captured as a
    [PStr] structure of items via
    [Ast_pattern.(pstr (many __))]; exactly one [Pstr_eval] item with
    no attributes must be present, and its expression must be an
    application spine [%%ax.el tag children attrs] (three items, no
    labels), desugared to:

    {[ let ax_el_tag = tag in
       let ax_el_base = Ax_ui.el ax_el_tag children in
       let ax_el_result =
         List.fold_left
           (fun ax_el_n (ax_el_k, ax_el_v) -> Ax_ui.attr ax_el_k ax_el_v ax_el_n)
           ax_el_base
           attrs
       in
       assert (Option.is_some (Ax_ui.tag ax_el_result));
       ax_el_result ]}

    [tag] must evaluate to a [string], [children] to an
    [Ax_ui.node list], and [attrs] to a [(string * string) list];
    mistyped payloads fail at compile time through ordinary type
    checking. The [assert] postcondition verifies the attribute fold
    preserved element-ness ([Ax_ui.tag] stays [Some _]). Malformed
    payloads — non-evaluation items, multiple items, non-application
    expressions, wrong item counts, or labeled arguments — raise a
    located error at the extension point. Generated bindings use the
    improbable [ax_el_*] prefix to avoid capture.

    [%%ax.text] expression extension. Same registration mechanism
    ([Extension.V3.declare] + [Driver.register_transformation]). The
    payload is captured as a [PStr] structure of items via
    [Ast_pattern.(pstr (many __))]; exactly one [Pstr_eval] item with
    no attributes must be present:

    {[%%ax.text "literal" or any string expression]}

    expands to:

    {[ let ax_text_s = <expr> in
       let ax_text_result = Ax_ui.text ax_text_s in
       assert (Option.is_none (Ax_ui.tag ax_text_result));
       ax_text_result ]}

    The payload expression must evaluate to a [string] (ordinary type
    checking enforces this against [Ax_ui.text]); the [assert]
    postcondition verifies the result is a non-element node
    ([Ax_ui.tag] is [None] — [Ax_ui.node] is only [Text] or [El]).
    Payloads with zero or multiple items, or non-evaluation items
    (type/module declarations), raise a located error at the
    extension point.

    [%%ax.attr] expression extension. Same registration and payload
    discipline ([PStr] items via [Ast_pattern.(pstr (many __))],
    exactly one attribute-free [Pstr_eval] item). The payload is an
    application spine [%%ax.attr key value node] (three expressions,
    no labels), desugared to:

    {[ let ax_attr_k = key in
       let ax_attr_v = value in
       let ax_attr_n = node in
       assert (Ax_ui.is_el ax_attr_n);
       let ax_attr_result = Ax_ui.attr ax_attr_k ax_attr_v ax_attr_n in
       assert (Option.is_some (Ax_ui.tag ax_attr_result));
       ax_attr_result ]}

    [key] and [value] must be [string]s and [node] an [Ax_ui.node]
    (ordinary type checking against [Ax_ui.attr] enforces this). The
    precondition [assert] requires the target to be an element —
    matching [Ax_html.attr]'s contract that applying [attr] to [Text]
    is a violation ([Ax_ui.is_el] fires before [Ax_ui.attr]'s own
    internal assert). The postcondition [assert] verifies the result
    stayed an element. Malformed payloads raise a located error at the
    extension point.

    [%%html] expression extension. Same registration and payload
    discipline ([PStr] items via [Ast_pattern.(pstr (many __))]),
    except the single [Pstr_eval] item must be a string *literal*
    ([Pexp_constant (Pconst_string _)]), e.g.
    [%%html {|<h1 class="title">Hi</h1>|}]. The literal is parsed at
    compile time as a small static HTML subset and desugared to
    ordinary [Ax_ui.el] / [Ax_ui.text] / [Ax_ui.attr] calls:

    - Text becomes [Ax_ui.text] (runtime HTML-escaping preserved);
      the entities [amp], [lt], [gt], [quot], [apos], and [#39] are
      decoded at expansion time so [&lt;] round-trips correctly.
      A literal [<] in text is markup, not text — there is no way to
      emit a raw [<] except via [&lt;].
    - [<tag attr="v" ...>children</tag>] becomes [Ax_ui.el tag
      children] with attributes applied left-to-right via [Ax_ui.attr]
      (render order matches source order).
    - [<tag ... />] is a self-closing element with no children.
    - The payload must have exactly one root node (element or text);
      comments, doctypes, processing instructions, unquoted attribute
      values, mismatched/unclosed tags, and stray closing tags are
      rejected with a located [Location.raise_errorf] at the extension
      point.

    Generated shape:

    {[ let ax_html_result = <desugared node expr> in
       assert (Option.is_some/is_none (Ax_ui.tag ax_html_result));
       ax_html_result ]]}

    The [assert] postcondition checks element-ness for element roots
    and text-ness for text roots. Because the markup is a compile-time
    literal, the expansion is pure constants plus [Ax_ui] calls — no
    payload expressions are evaluated and nothing is captured.

    [%%ax.styled] expression extension. Same registration and payload
    discipline ([PStr] items via [Ast_pattern.(pstr (many __))],
    exactly one attribute-free [Pstr_eval] item). The payload is an
    application spine [%%ax.styled style node] (two expressions, no
    labels), desugared to:

    {[ let ax_styled_s = style in
       let ax_styled_n = node in
       assert (Ax_ui.is_el ax_styled_n);
       let ax_styled_result = Ax_ui.with_style ax_styled_s ax_styled_n in
       assert (Option.is_some (Ax_ui.tag ax_styled_result));
       ax_styled_result ]]}

    [style] must evaluate to an [Ax_style.t] (typically
    [Ax_style.class_]/[Ax_style.classes]/[Ax_style.style]) and [node]
    to an [Ax_ui.node] — ordinary type checking against
    [Ax_ui.with_style] enforces this, and sub-expressions stay visible
    to the typechecker and [ocamllsp] (unlike [%%html]'s string
    literal). The precondition [assert] requires an element target,
    matching [Ax_html.attr]'s contract that styling a [Text] node is
    a violation; the postcondition [assert] verifies the result stayed
    an element. Malformed payloads raise a located error at the
    extension point.
*)
