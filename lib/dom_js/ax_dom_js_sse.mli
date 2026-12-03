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

(** [connect url f] opens an [EventSource] to [url] (must be non-blank)
    and invokes [f] with an [Ax_types.Sse.event] for every incoming
    [message] event. The event's [data] is the message payload and
    [id] is [lastEventId] when non-empty; [event] is ["message"].

    Precondition: [String.trim url <> ""].
    Postcondition: returns an open source; [close] releases it. *)
val connect : string -> (Ax_types.Sse.event -> unit) -> t

(** [close t] closes the underlying [EventSource]. Single-shot:
    calling [close] twice on the same source raises [Assert_failure].

    Precondition: [t] has not been closed. *)
val close : t -> unit
