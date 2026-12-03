let view count =
  Ax_ui.el "p" [ Ax_ui.attr "id" "count" (Ax_ui.text (Printf.sprintf "count=%d" count)) ]
;;

let () =
  let target = "#app" in
  let doc = ref (Ax_dom_js.create ()) in
  let count = Signal.make 0 in
  let mount () = doc := Ax_dom_js.mount target (view (Signal.get count)) !doc in
  mount ();
  Signal.subscribe (fun _ -> mount ()) count;
  Printf.printf
    "initial: %s\n"
    (match Ax_dom_js.mounted_html target !doc with
     | Some html -> html
     | None -> "<none>");
  Signal.set count 1;
  Printf.printf
    "after_set: %s\n"
    (match Ax_dom_js.mounted_html target !doc with
     | Some html -> html
     | None -> "<none>");
  doc := Ax_dom_js.unmount target !doc;
  Printf.printf
    "after_unmount: %s\n"
    (match Ax_dom_js.mounted_html target !doc with
     | Some html -> html
     | None -> "<none>");
  Printf.printf "mounts=%d\n" (List.length (Ax_dom_js.mounts !doc))
;;
