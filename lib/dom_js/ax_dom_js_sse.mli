(** Browser [EventSource] adapter mapping Server-Sent Events onto
    [Ax_types.Sse.event] frames.

    This module is the only place in [lib/dom_js] that touches the
    [EventSource] API; [ax-ui] remains free of browser dependencies.
    Incoming [message] events are converted to [Ax_types.Sse.event]
    values carrying the frame [data] and, when non-empty, the SSE
    [lastEventId] as [id]. Custom [event:] types are not dispatched —
    [EventSource.onmessage] only fires for unnamed/message events. *)

(** An open [EventSource] connection. Abstract; close with [close]. *)
type t

(** Coarse connection state reported by the underlying [EventSource].

    - [Connecting]: the source was just created and has not yet fired
      [open]; also the state after a failed attempt while the browser
      retries (the browser does not distinguish "first connect" from
      "reconnect" in [onerror]).
    - [Open]: the [open] event fired; messages may arrive.
    - [Error]: the [error] event fired (connection refused, network
      failure, or the server closed the stream). The browser keeps
      retrying automatically; a later successful reconnect fires
      [open] again and the state returns to [Open]. *)
type state =
  | Connecting
  | Open
  | Error

(** [connect ?on_state url f] opens an [EventSource] to [url] (must be
    non-blank) and invokes [f] with an [Ax_types.Sse.event] for every
    incoming [message] event. The event's [data] is the message payload
    and [id] is [lastEventId] when non-empty; [event] is ["message"].

    When [on_state] is given, it is invoked on every connection-state
    transition ([Connecting] -> [Open] / [Error], and back to [Open] on
    reconnect). Transitions to the same state are not re-reported.

    Precondition: [String.trim url <> ""].
    Postcondition: returns an open source in state [Connecting];
    [close] releases it. *)
val connect : ?on_state:(state -> unit) -> string -> (Ax_types.Sse.event -> unit) -> t

(** [state t] returns the last reported connection state of [t]. *)
val state : t -> state

(** [close t] closes the underlying [EventSource]. Single-shot:
    calling [close] twice on the same source raises [Assert_failure].
    Closing does not fire [on_state] — the state remains whatever was
    last reported by the browser.

    Precondition: [t] has not been closed. *)
val close : t -> unit
