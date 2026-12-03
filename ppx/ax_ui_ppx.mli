(** Build-time PPX plugin for [ax-ui].

    Registers the [ax_query] type deriver (the [ax.query] query-string
    helper). Applying [[@@deriving ax_query]] to a record type whose fields
    are all [string] or [string option] generates:

    {[ val of_query_pairs : (string * string) list -> t ]}

    Semantics: the first pair matching a key wins (duplicate keys are ignored
    after the first occurrence), values are used verbatim with no
    percent-decoding, unknown keys are ignored, and a missing key for a
    required [string] field raises [Invalid_argument]. Optional
    [string option] fields yield [None] when the key is absent.
*)
