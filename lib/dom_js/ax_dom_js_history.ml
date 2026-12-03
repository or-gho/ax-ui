open Js_of_ocaml

let current_path () = Js.to_string Dom_html.window##.location##.pathname

let push_path path =
  assert (path <> "");
  assert (path.[0] = '/');
  Dom_html.window##.history##pushState Js.null (Js.string "") (Js.some (Js.string path))
;;

let on_popstate f =
  ignore
    (Dom_html.addEventListener
       Dom_html.window
       Dom_html.Event.popstate
       (Dom_html.listener (fun (_ : Dom_html.popStateEvent Js.t) -> f (current_path ())))
       Js._false)
;;
