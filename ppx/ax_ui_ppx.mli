(** Build-time PPX plugin for [ax-ui].

    Registers two type derivers via [Ppxlib.Deriving.add] with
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
    [[@@deriving ax_sse]] to a record describing an SSE payload generates:

    {[ val to_sse_event : t -> Ax_types.Sse.event ]}

    Field contract: a required [data : string] field is mandatory; [event]
    and [id] accept [string] (passed as [~event]/[~id], always present) or
    [string option] (passed as [?event]/[?id], forwarded verbatim); [retry_ms]
    accepts [int] or [int option] likewise. Other field names, non-record
    kinds, empty records, type parameters, and multi-declaration groups are
    rejected with a located error.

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
*)
