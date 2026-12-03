open Js_of_ocaml

type t =
  { es : EventSource.eventSource Js.t
  ; mutable closed : bool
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

let connect url f =
  assert (String.trim url <> "");
  let es = new%js EventSource.eventSource (Js.string url) in
  es##.onmessage := Dom.listener (dispatch f);
  { es; closed = false }
;;

let close t =
  assert (not t.closed);
  t.closed <- true;
  t.es##close
;;
