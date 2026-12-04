(** Minimal pure reactive primitive for the [ax-ui] layer.

    A [Signal.t] is a mutable cell holding a value of type [a]; readers
    observe the current value via [get], writers replace it via [set].
    [map] derives a new signal that recomputes eagerly whenever its
    source changes. No DOM, [js_of_ocaml], subscriber graph beyond
    direct derivation, or cycle detection yet. *)

(** A mutable reactive cell holding a value of type [a]. The
    representation is private; all access goes through [make], [get],
    [set], [update], and [map]. *)
type 'a t

(** [make v] creates a new signal holding [v].

    Postcondition: [get (make v) = v]. *)
val make : 'a -> 'a t

(** [get s] returns the current value of [s].

    Postcondition: [get s] equals the most recent value passed to
    [make], [set], or a successful [update] for [s]. *)
val get : 'a t -> 'a

(** [set s v] replaces the value of [s] with [v] and synchronously
    notifies all derived signals, which recompute and propagate in turn.

    Postcondition: [get s = v] immediately after the call returns, and
    every [map]-derived signal of [s] holds [f v] once notification
    completes. *)
val set : 'a t -> 'a -> unit

(** [update f s] replaces the value of [s] with [f (get s)] — a
    read-modify-write in one step, notifying derived signals like
    [set].

    Postcondition: [get s = f old] where [old] is the value of [s]
    immediately before the call. *)
val update : ('a -> 'a) -> 'a t -> unit

(** [map f src] creates a derived signal holding [f (get src)],
    recomputed eagerly every time [src] changes via [set] or [update].
    Chained [map]s propagate depth-first in derivation order.

    Postcondition: at every quiescent point (after any [set]/[update]
    notification completes), [get (map f src) = f (get src)].

    Note: the result is a regular signal — writing to it directly with
    [set] is permitted by the type but breaks the derivation invariant
    until the next source change. Treat derived signals as read-only. *)
val map : ('a -> 'b) -> 'a t -> 'b t

(** [map2 f s1 s2] creates a derived signal holding
    [f (get s1) (get s2)], recomputed eagerly whenever either source
    changes via [set] or [update]. This is the two-source analogue of
    [map]; for three or more sources, nest [map2] calls.

    Postcondition: at every quiescent point (after any [set]/[update]
    notification completes), [get (map2 f s1 s2) = f (get s1) (get s2)].

    Note: like [map], the result is a regular signal — treat it as
    read-only. When [s1] and [s2] share a common ancestor, a single
    upstream change may transiently recompute the result with one
    source updated and the other still stale (a "glitch"); the value is
    always correct again once propagation completes. *)
val map2 : ('a -> 'b -> 'c) -> 'a t -> 'b t -> 'c t

(** [map3 f s1 s2 s3] creates a derived signal holding
    [f (get s1) (get s2) (get s3)], recomputed eagerly whenever any of
    the three sources changes via [set] or [update]. This is the
    three-source analogue of [map2]; for more sources, nest [map2] and
    [map3] calls.

    Postcondition: at every quiescent point (after any [set]/[update]
    notification completes), [get (map3 f s1 s2 s3) = f (get s1)
    (get s2) (get s3)].

    Note: like [map] and [map2], the result is a regular signal —
    treat it as read-only, and shared-ancestor updates may transiently
    produce mixed-source intermediate values that settle once
    propagation completes. *)
val map3 : ('a -> 'b -> 'c -> 'd) -> 'a t -> 'b t -> 'c t -> 'd t

(** [distinct eq src] creates a derived signal that mirrors [src]
    but suppresses propagation while [eq] reports the incoming value
    equal to the current one: listeners of the result fire only on
    genuine changes under [eq]. [eq] should be an equivalence relation
    — [(=)] for structural equality, or a custom comparator such as
    case-insensitive string equality.

    Postcondition: at every quiescent point, [eq (get (distinct eq
    src)) (get src)] holds; the result's listeners are notified exactly
    when [src] changes to a value not [eq]-equal to the previous
    propagated value. Like [map], the result is a regular signal —
    treat it as read-only. *)
val distinct : ('a -> 'a -> bool) -> 'a t -> 'a t

(** [scan step init src] creates a stateful derived signal: it starts
    holding [init], and on every change of [src] (via [set] or
    [update]) folds the new source value into an internal accumulator
    with [step] and publishes the result. This is the classic
    scan/fold-over-time combinator — e.g. running totals, event
    histories, or model accumulation.

    Postcondition: [get (scan step init src) = init] before the first
    source change; after the [n]-th change with source values
    [v1] .. [vn], the result equals [step (... (step init v1) ...)
    vn] — each [step] applied exactly once per notification, in
    order.

    Note: like [map], the result is a regular signal — treat it as
    read-only. The accumulator is internal state: writes to [src]
    that do not change its value still trigger [step] (scan folds per
    notification, not per distinct value — compose with [distinct] to
    suppress). *)
val scan : ('acc -> 'a -> 'acc) -> 'acc -> 'a t -> 'acc t

(** [filter_map f init src] creates a derived signal seeded with
    [init]: on every change of [src], [f (get src)] is evaluated and
    [Some v] publishes [v] while [None] leaves the current value
    unchanged. This is [map] with a hold/skip channel — e.g. only
    updating a model when parsing or validation succeeds, without
    threading an accumulator like [scan].

    Postcondition: [get (filter_map f init src) = init] until the
    first [Some _] result; thereafter it always equals the [v] of the
    most recent notification for which [f] returned [Some v]. Unlike
    [scan], [f] sees only the source value — no accumulated state.

    Note: like [map], the result is a regular signal — treat it as
    read-only. *)
val filter_map : ('a -> 'b option) -> 'b -> 'a t -> 'b t

(** [merge s1 s2] creates a derived signal holding [get s1]
    initially; whenever either source changes via [set] or
    [update], the result takes the new value of the source that
    changed — a last-write-wins union of two same-typed streams.
    This is the choice/union analogue of [map2]'s pairing: useful
    for merging independent event sources (e.g. two input fields
    feeding one model) without an explicit tagged-sum type.

    Postcondition: [get (merge s1 s2) = get s1] before any source
    change; after [set s1 v] it equals [v], and after [set s2 w] it
    equals [w]. At every quiescent point it equals the value of the
    source most recently written via [set] or [update].

    Note: like [map], the result is a regular signal — treat it as
    read-only. When [s1] and [s2] are updated in the same synchronous
    burst, the value reflects whichever notification ran last. *)
val merge : 'a t -> 'a t -> 'a t

(** [zip s1 s2] creates a derived signal holding the pair
    [(get s1, get s2)], recomputed eagerly whenever either source
    changes via [set] or [update]. This is the tuple-pairing analogue
    of [merge]'s union: where [merge] collapses two same-typed
    streams into one last-write-wins value, [zip] keeps both latest
    values side by side — e.g. pairing a model signal with a status
    signal for rendering.

    Postcondition: at every quiescent point (after any [set]/[update]
    notification completes), [get (zip s1 s2) = (get s1, get s2)].

    Note: like [map2] (which [zip] is defined in terms of), the
    result is a regular signal — treat it as read-only, and
    shared-ancestor updates may transiently produce mixed-source
    intermediate values that settle once propagation completes. *)
val zip : 'a t -> 'b t -> ('a * 'b) t

(** [subscribe f s] attaches [f] to [s] so that it is invoked with the
    new value whenever [s] changes via [set] or [update]. [f] is NOT
    invoked at subscription time — only on subsequent changes.
    Listeners run in subscription order after the value is written, so
    [f] observes the post-update value via [get]-equivalent timing.

    There is no unsubscribe; the listener lives as long as [s]. *)
val subscribe : ('a -> unit) -> 'a t -> unit

(** [dispatch step state msg] applies the pure reducer [step] to the
    current model of [state] with message [msg], writing the result via
    [update] — so derived signals and subscribers are notified exactly
    as for a direct [set].

    Postcondition: [get state = step old_model msg] where [old_model]
    is the value of [state] immediately before the call. *)
val dispatch : ('model -> 'msg -> 'model) -> 'model t -> 'msg -> unit
