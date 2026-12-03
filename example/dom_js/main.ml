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

let state_label = function
  | Ax_dom_js_sse.Connecting -> "connecting"
  | Ax_dom_js_sse.Open -> "open"
  | Ax_dom_js_sse.Error -> "error"
;;

let view_status s = Ax_ui.el "span" [ Ax_ui.text (state_label s) ]

let () =
  let scope = Ax_dom_js_island.create () in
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
  Ax_dom_js_island.mount_signal
    ~target:"#app"
    view_page
    (Client_router.current router)
    scope;
  Ax_dom_js_island.mount_signal ~target:"#query" view_query query_sig scope;
  Ax_dom_js_island.mount_signal ~target:"#events" view_events events_sig scope;
  Ax_dom_js_island.mount_signal ~target:"#status" view_status status_sig scope;
  let sse =
    Ax_dom_js_sse.connect
      ~on_state:(Signal.set status_sig)
      "/events"
      (push_event events_sig)
  in
  Ax_dom_js_island.on_dispose (fun () -> Ax_dom_js_sse.close sse) scope;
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
      "%s path=%s status=%s\n"
      tag
      (Ax_dom_js_history.current_path ())
      (state_label (Signal.get status_sig))
  in
  show "init";
  navigate "/about";
  show "about";
  navigate "/users/42?tab=info&debug=1#top";
  show "user";
  Ax_dom_js_island.dispose scope;
  show "disposed"
;;
