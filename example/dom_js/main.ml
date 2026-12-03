let routes =
  match
    Ax_ui.routes
      [ Ax_types.Method.Get, "/", "home"
      ; Ax_types.Method.Get, "/about", "about"
      ; Ax_types.Method.Get, "/users/:id", "user"
      ]
  with
  | Ok r -> r
  | Error e -> failwith e
;;

let view_page result =
  match result with
  | Ax_ui.Matched ("home", _) -> Ax_ui.el "h1" [ Ax_ui.text "Home" ]
  | Ax_ui.Matched ("about", _) -> Ax_ui.el "h1" [ Ax_ui.text "About" ]
  | Ax_ui.Matched ("user", params) ->
    let id =
      match Ax_router.Params.get params "id" with
      | Some s -> s
      | None -> "?"
    in
    Ax_ui.el "h1" [ Ax_ui.text ("User " ^ id) ]
  | Ax_ui.Matched (_, _) -> Ax_ui.el "p" [ Ax_ui.text "unknown" ]
  | Ax_ui.No_route -> Ax_ui.el "p" [ Ax_ui.text "not found" ]
  | Ax_ui.Method_not_allowed _ -> Ax_ui.el "p" [ Ax_ui.text "method not allowed" ]
;;

let view_query params =
  let body =
    match params with
    | [] -> "(no query params)"
    | _ -> String.concat "\n" (List.map (fun (k, v) -> k ^ "=" ^ v) params)
  in
  Ax_ui.el "pre" [ Ax_ui.text body ]
;;

let max_events = 20

let view_events events =
  let body =
    match events with
    | [] -> "(no events)"
    | _ ->
      String.concat
        "\n"
        (List.map Ax_types.Sse.to_debug_string (List.filteri (fun i _ -> i < 5) events))
  in
  Ax_ui.el "pre" [ Ax_ui.text body ]
;;

let push_event events_sig ev =
  Signal.update
    (fun es -> ev :: List.filteri (fun i _ -> i < max_events - 1) es)
    events_sig
;;

let view_status = function
  | Ax_dom_js_sse.Connecting -> Ax_ui.el "span" [ Ax_ui.text "connecting" ]
  | Ax_dom_js_sse.Open -> Ax_ui.el "span" [ Ax_ui.text "open" ]
  | Ax_dom_js_sse.Error -> Ax_ui.el "span" [ Ax_ui.text "error" ]
;;

let () =
  let target = "#app" in
  let query_target = "#query" in
  let events_target = "#events" in
  let status_target = "#status" in
  let doc = ref (Ax_dom_js.create ()) in
  let query_sig = Signal.make [] in
  let events_sig = Signal.make [] in
  let status_sig = Signal.make Ax_dom_js_sse.Connecting in
  let sync_query path =
    let _pathname, suffix = Ax_dom_js_history.split_path path in
    Signal.set query_sig (Ax_dom_js_history.parse_query suffix)
  in
  let initial = Ax_dom_js_history.current_path () in
  let pathname, _suffix = Ax_dom_js_history.split_path initial in
  sync_query initial;
  let router = Client_router.create routes Ax_types.Method.Get pathname in
  let binding =
    Ax_ui.bind_with
      Ax_dom_js.dom_backend
      target
      view_page
      (Client_router.current router)
      doc
  in
  let query_binding =
    Ax_ui.bind_with Ax_dom_js.dom_backend query_target view_query query_sig doc
  in
  let events_binding =
    Ax_ui.bind_with Ax_dom_js.dom_backend events_target view_events events_sig doc
  in
  let status_binding =
    Ax_ui.bind_with Ax_dom_js.dom_backend status_target view_status status_sig doc
  in
  let sse =
    Ax_dom_js_sse.connect
      ~on_state:(Signal.set status_sig)
      "/events"
      (push_event events_sig)
  in
  let navigate path =
    assert (String.length path > 0 && path.[0] = '/');
    let route_path, _suffix = Ax_dom_js_history.split_path path in
    Client_router.navigate Ax_types.Method.Get route_path router;
    Ax_dom_js_history.push_path path;
    sync_query path
  in
  Ax_dom_js_history.on_popstate (fun path ->
    let route_path, _suffix = Ax_dom_js_history.split_path path in
    Client_router.navigate Ax_types.Method.Get route_path router;
    sync_query path);
  let show tag =
    Printf.printf
      "%s=%s\n"
      tag
      (match Ax_dom_js.mounted_html target !doc with
       | Some h -> h
       | None -> "<none>")
  in
  show "init";
  navigate "/about";
  show "about";
  navigate "/users/42?tab=info&debug=1#top";
  show "user";
  Ax_ui.unbind binding;
  Ax_ui.unbind query_binding;
  Ax_ui.unbind events_binding;
  Ax_ui.unbind status_binding;
  Ax_dom_js_sse.close sse;
  doc := Ax_dom_js.unmount_all !doc;
  show "after_unmount_all";
  Printf.printf "mounts=%d\n" (List.length (Ax_dom_js.mounts !doc))
;;
