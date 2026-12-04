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

(** [path r] returns a derived signal holding the path component of
    the current request — the [string] half of [request r]. Built once
    at [create] and shared across calls, so it is safe to hand to
    renderers or subscribe to directly (unlike a fresh [Signal.map]
    per call, which would accumulate listeners).

    Postcondition: at every quiescent point, [Signal.get (path r) =
    snd (Signal.get (request r))]. Like [current], the result is
    read-only — do not [Signal.set] it directly. *)
val path : 'a t -> string Signal.t

(** [http_method r] returns a derived signal holding the method
    component of the current request — the [Ax_types.Method.t] half
    of [request r]. Built once at [create] and shared across calls.
    Named [http_method] because [method] is an OCaml keyword.

    Postcondition: at every quiescent point, [Signal.get
    (http_method r) = fst (Signal.get (request r))]. Like [current],
    the result is read-only — do not [Signal.set] it directly. *)
val http_method : 'a t -> Ax_types.Method.t Signal.t

(** [navigate meth path r] sets the router's request to [(meth, path)]
    via [Signal.set], which propagates to the derived [current] signal
    and all of its subscribers/maps. The previous request is pushed
    onto the back stack and the forward stack is cleared. [meth] and
    [path] come first so [r |> Client_router.navigate meth path]
    pipes cleanly.

    Postcondition: [Signal.get (request r) = (meth, path)] and
    [Signal.get (current r)] reflects the new lookup. *)
val navigate : Ax_types.Method.t -> string -> 'a t -> unit

(** [replace meth path r] sets the router's request to [(meth, path)]
    WITHOUT recording it in the navigation history — unlike [navigate],
    the back and forward stacks are left untouched, so [back r] still
    returns to the entry before the replaced one and the replaced
    request never appears in history. Use for redirects and URL
    normalization where the intermediate request should not be
    navigable back to. Like [navigate], [meth] and [path] come first
    so [r |> Client_router.replace meth path] pipes cleanly.

    Postcondition: [Signal.get (request r) = (meth, path)] and
    [Signal.get (current r)] reflects the new lookup;
    [can_go_back r] and [can_go_forward r] are unchanged. *)
val replace : Ax_types.Method.t -> string -> 'a t -> unit

(** [can_go_back r] reports whether [back r] would change the
    request — true iff at least one [navigate] has recorded a previous
    request. Point-in-time predicate (not a signal): re-check after
    each navigation, or use [can_go_back_signal] for a reactive view. *)
val can_go_back : 'a t -> bool

(** [can_go_forward r] reports whether [forward r] would change the
    request — true iff a [back] has been taken since the last
    [navigate]. Point-in-time predicate (not a signal): re-check after
    each navigation, or use [can_go_forward_signal] for a reactive
    view. *)
val can_go_forward : 'a t -> bool

(** [can_go_back_signal r] returns a [bool Signal.t] tracking
    [can_go_back r] reactively: it holds [false] initially (the stacks
    start empty) and notifies subscribers whenever a [navigate],
    [back], or [forward] changes whether the back stack is non-empty.
    Subscribe or [Signal.map] over it directly — e.g. to enable or
    disable a back button without manual re-checks. The signal is
    created once at [create] and shared across calls.

    Postcondition: at every quiescent point, [Signal.get
    (can_go_back_signal r) = can_go_back r]. Like [current], the
    result is read-only — do not [Signal.set] it directly. *)
val can_go_back_signal : 'a t -> bool Signal.t

(** [can_go_forward_signal r] returns a [bool Signal.t] tracking
    [can_go_forward r] reactively: it holds [false] initially and
    notifies subscribers whenever a [navigate], [back], or [forward]
    changes whether the forward stack is non-empty. Created once at
    [create] and shared across calls.

    Postcondition: at every quiescent point, [Signal.get
    (can_go_forward_signal r) = can_go_forward r]. Like [current],
    the result is read-only — do not [Signal.set] it directly. *)
val can_go_forward_signal : 'a t -> bool Signal.t

(** [back r] restores the most recently navigated-away request, if
    any, moving the current request onto the forward stack. No-op when
    the back stack is empty. History is recorded only by [navigate] —
    direct [Signal.set] on [request r] bypasses the stacks.

    Postcondition: when the back stack was non-empty, [request r]
    becomes the popped entry and [can_go_forward r] is true; when
    empty, [r] is unchanged. *)
val back : 'a t -> unit

(** [forward r] re-applies the most recently backed-from request, if
    any, moving the current request onto the back stack. No-op when
    the forward stack is empty. Like [back], only [navigate] and
    [back]/[forward] themselves maintain the stacks.

    Postcondition: when the forward stack was non-empty, [request r]
    becomes the popped entry and [can_go_back r] is true; when empty,
    [r] is unchanged. *)
val forward : 'a t -> unit

(** [matched r] returns a derived signal holding [Some v] when the
    current route lookup is [Ax_ui.Matched (v, _)], and [None] for
    [Ax_ui.No_route] and [Ax_ui.Method_not_allowed]. It is the
    value-only projection of [current] — useful for rendering the
    matched page value without matching on the full
    [Ax_ui.route_result] at every read. Built once at [create] and
    shared across calls, like [path], [http_method], and [params] —
    repeated calls return the same signal, so subscribing or mapping
    over it does not accumulate listeners.

    Postcondition: at every quiescent point,
    [Signal.get (matched r) = (match Signal.get (current r) with
    Ax_ui.Matched (v, _) -> Some v | _ -> None)]. Like [current], the
    result is read-only — do not [Signal.set] it directly. *)
val matched : 'a t -> 'a option Signal.t

(** [params r] returns a derived signal holding the path parameters
    of the current route match — the [Ax_router.Params.t] extracted
    by the pattern (e.g. ["id" => "42"] for [/users/:id]). Holds
    [Ax_router.Params.empty] while the lookup is [Ax_ui.No_route] or
    [Ax_ui.Method_not_allowed]. Built once at [create] and shared
    across calls, like [path] and [http_method].

    Postcondition: at every quiescent point, [Signal.get (params r)
    = (match Signal.get (current r) with Ax_ui.Matched (_, p) -> p |
    _ -> Ax_router.Params.empty)]. Like [current], the result is
    read-only — do not [Signal.set] it directly. *)
val params : 'a t -> Ax_router.Params.t Signal.t
