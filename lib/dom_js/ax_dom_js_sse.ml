open Js_of_ocaml

type state =
  | Connecting
  | Open
  | Error

type t =
  { es : EventSource.eventSource Js.t
  ; mutable closed : bool
  ; mutable st : state
  ; on_state : state -> unit
  }

let dispatch
      f
      (ev : (EventSource.eventSource, Js.js_string Js.t) Dom_html.messageEvent Js.t)
  =
  let data = Js.to_string ev##.data in
  let id = Js.to_string ev##.lastEventId in
  let evt =
    if id = ""
    then Ax_types.Sse.event ~event:"message" data
    else Ax_types.Sse.event ~event:"message" ~id data
  in
  f evt
;;

let set_state t s =
  if t.st <> s
  then (
    t.st <- s;
    t.on_state s)
;;

let connect ?(on_state = ignore) url f =
  assert (String.trim url <> "");
  let es = new%js EventSource.eventSource (Js.string url) in
  let t = { es; closed = false; st = Connecting; on_state } in
  es##.onmessage := Dom.listener (dispatch f);
  es##.onopen := Dom.listener (fun _ -> set_state t Open);
  es##.onerror := Dom.listener (fun _ -> set_state t Error);
  t
;;

let state t = t.st

let close t =
  assert (not t.closed);
  t.closed <- true;
  t.es##close
;;
