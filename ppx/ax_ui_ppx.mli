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
*)
