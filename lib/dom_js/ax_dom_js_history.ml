open Js_of_ocaml

let current_path () =
  let loc = Dom_html.window##.location in
  let pathname = Js.to_string loc##.pathname in
  let search = Js.to_string loc##.search in
  let hash = Js.to_string loc##.hash in
  let path = pathname ^ search ^ hash in
  assert (path <> "" && path.[0] = '/');
  path
;;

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

let split_path s =
  let n = String.length s in
  let rec find i =
    if i >= n then n else if s.[i] = '?' || s.[i] = '#' then i else find (i + 1)
  in
  let i = find 0 in
  let pathname = String.sub s 0 i in
  let suffix = String.sub s i (n - i) in
  assert (String.length suffix = 0 || suffix.[0] = '?' || suffix.[0] = '#');
  pathname, suffix
;;

let parse_query s =
  let s =
    if String.length s > 0 && s.[0] = '?' then String.sub s 1 (String.length s - 1) else s
  in
  let s =
    match String.index_opt s '#' with
    | Some i -> String.sub s 0 i
    | None -> s
  in
  let pairs =
    List.filter_map
      (fun seg ->
         if seg = ""
         then None
         else (
           let key, value =
             match String.index_opt seg '=' with
             | Some i ->
               String.sub seg 0 i, String.sub seg (i + 1) (String.length seg - i - 1)
             | None -> seg, ""
           in
           Some (key, value)))
      (String.split_on_char '&' s)
  in
  assert (
    List.for_all
      (fun (key, _) ->
         String.for_all (fun c -> c <> '=' && c <> '&' && c <> '?' && c <> '#') key)
      pairs);
  pairs
;;
