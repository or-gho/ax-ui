(** Elm-style Model-View-Update runtime over [Signal.t].

    An [Ax_ui_mvu.t] bundles a reactive model signal, a pure
    [update] transition, and an effectful [exec] handler. [dispatch]
    applies one message at a time: [update] produces the next model
    and a command list, the model signal is set (notifying views and
    subscribers synchronously), then each command runs through
    [exec] with [dispatch t] as its emit channel.

    Synchronous re-entrant [dispatch] calls made from inside [exec]
    — directly or via multi-command lists — are appended to a FIFO
    queue and drained only after the current message's command list
    finishes. State updates therefore never interleave: each
    [update]/[Signal.set] pair runs to completion before the next
    queued message is processed. Commands emitted by [init] go
    through the same queue, so initial effects cannot bypass FIFO
    ordering either. *)

(** An instantiated MVU program: a model signal plus its pure
    [update] and effectful [exec]. Abstract — all access goes
    through [create], [model], [state], and [dispatch]. *)
type ('model, 'msg, 'cmd) t

(** [create ~init ~update ~exec] builds a program. [init ()] returns
    the initial model and its command list; [update msg model]
    returns the next model and the commands it emits;
    [exec cmd emit] performs one command's effects, where [emit] is
    [dispatch t] — commands may synchronously dispatch further
    messages.

    The initial command list is executed in order during [create];
    any messages they emit are queued and drained FIFO before
    [create] returns, so by the time [create] yields, every
    synchronous effect of [init] has settled.

    Precondition: [exec] must not raise for well-formed commands;
    an exception propagates out of [create]/[dispatch] and leaves
    the in-dispatch guard reset (via [Fun.protect]).
    Postcondition: [state t = fst (init ())] plus the effect of
    draining the initial command queue; [model t] is a live signal
    views can subscribe to. *)
val create
  :  init:(unit -> 'model * 'cmd list)
  -> update:('msg -> 'model -> 'model * 'cmd list)
  -> exec:('cmd -> ('msg -> unit) -> unit)
  -> ('model, 'msg, 'cmd) t

(** [model t] returns the program's model signal — the reactive
    value views bind to (e.g. via [Ax_ui.bind_with]). Read-only in
    practice: write through [dispatch], not [Signal.set]. *)
val model : ('model, 'msg, 'cmd) t -> 'model Signal.t

(** [state t] is [Signal.get (model t)] — a snapshot of the current
    model. Equals the result of folding every dispatched message
    through [update] in FIFO order. *)
val state : ('model, 'msg, 'cmd) t -> 'model

(** [dispatch t msg] enqueues [msg] for processing. When called
    outside a dispatch cycle it becomes the head of a new cycle:
    [update msg (state t)] produces [model' * cmds], the model
    signal is set to [model'] (notifying subscribers), then each
    command runs via [exec cmd (dispatch t)]; messages dispatched
    re-entrantly from [exec] are queued FIFO and processed by the
    same cycle once the current command list completes. When called
    re-entrantly (inside [exec] of an in-flight cycle), [msg] is
    appended to the queue and processed in order — never
    interleaved with the current message's remaining commands.

    Postcondition: once the outermost [dispatch] call returns, the
    queue is empty and [state t] reflects every message processed
    in FIFO order. *)
val dispatch : ('model, 'msg, 'cmd) t -> 'msg -> unit
