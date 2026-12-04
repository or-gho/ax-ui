(** Minimal headless client router for the [ax-ui] layer.

    Composes an immutable [Ax_ui.routes] table with [Signal]-backed
    reactive state: the current [(method, path)] request lives in a
    [Signal.t], and the lookup result is a derived signal that
    recomputes automatically on every [navigate]. No DOM, history API,
    or browser dependencies — pure headless navigation state. *)

(** A headless router bound to a route table. Abstract; the current
    request and its lookup result are observable via [request] and
    [current]. *)
type 'a t

(** [create routes meth path] builds a router over [routes] with the
    initial request [(meth, path)]. The current lookup result is
    computed eagerly at creation.

    Postcondition: [current r] equals
    [Ax_ui.route_lookup routes meth path] at quiescence. *)
val create : 'a Ax_ui.routes -> Ax_types.Method.t -> string -> 'a t

(** [request r] returns the signal holding the current
    [(method, path)] request. It is a regular signal — direct [set]
    bypasses [navigate] but produces the same derived update. *)
val request : 'a t -> (Ax_types.Method.t * string) Signal.t

(** [current r] returns the derived signal holding the
    [Ax_ui.route_result] for the current request. Recomputed eagerly
    whenever [request] changes (via [navigate] or direct [Signal.set]).

    Postcondition: [Signal.get (current r)] always equals
    [Ax_ui.route_lookup routes m p] for the current [(m, p)]. *)
val current : 'a t -> 'a Ax_ui.route_result Signal.t

(** [navigate meth path r] sets the router's request to [(meth, path)]
    via [Signal.set], which propagates to the derived [current] signal
    and all of its subscribers/maps. [meth] and [path] come first so
    [r |> Client_router.navigate meth path] pipes cleanly.

    Postcondition: [Signal.get (request r) = (meth, path)] and
    [Signal.get (current r)] reflects the new lookup. *)
val navigate : Ax_types.Method.t -> string -> 'a t -> unit

(** [matched r] returns a derived signal holding [Some v] when the
    current route lookup is [Ax_ui.Matched (v, _)], and [None] for
    [Ax_ui.No_route] and [Ax_ui.Method_not_allowed]. It is the
    value-only projection of [current] — useful for rendering the
    matched page value without matching on the full
    [Ax_ui.route_result] at every read.

    Postcondition: at every quiescent point,
    [Signal.get (matched r) = (match Signal.get (current r) with
    Ax_ui.Matched (v, _) -> Some v | _ -> None)]. Like [current], the
    result is read-only — do not [Signal.set] it directly. *)
val matched : 'a t -> 'a option Signal.t
