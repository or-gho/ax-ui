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

let () =
  let target = "#app" in
  let doc = ref (Ax_dom_js.create ()) in
  let router =
    Client_router.create routes Ax_types.Method.Get (Ax_dom_js_history.current_path ())
  in
  let binding =
    Ax_ui.bind_with
      Ax_dom_js.dom_backend
      target
      view_page
      (Client_router.current router)
      doc
  in
  let navigate path =
    Client_router.navigate Ax_types.Method.Get path router;
    Ax_dom_js_history.push_path path
  in
  Ax_dom_js_history.on_popstate (fun path ->
    Client_router.navigate Ax_types.Method.Get path router);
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
  navigate "/users/42";
  show "user";
  Ax_ui.unbind binding;
  doc := Ax_dom_js.unmount_all !doc;
  show "after_unmount_all";
  Printf.printf "mounts=%d\n" (List.length (Ax_dom_js.mounts !doc))
;;
