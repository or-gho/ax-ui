open Js_of_ocaml

let current_path () = Js.to_string Dom_html.window##.location##.pathname

let push_path path =
  assert (path <> "");
  assert (path.[0] = '/');
  Dom_html.window##.history##pushState Js.null (Js.string "") (Js.some (Js.string path))
;;
