open Js_of_ocaml

type entry =
  { target : string
  ; element : Dom_html.element Js.t
  ; node : Ax_html.node
  }

type doc = { mutable entries : entry list }

let create () = { entries = [] }

let rec node_to_child : Ax_html.node -> Dom.child_node = function
  | Ax_html.Text s -> Dom.text (Js.string s)
  | Ax_html.El (tag, attrs, children) ->
    let el = (Dom_html.document##createElement (Js.string tag) : Dom_html.element Js.t) in
    List.iter
      (fun (name, value) -> el##setAttribute (Js.string name) (Js.string value))
      attrs;
    Dom.append el (List.map node_to_child children);
    Dom.node el
;;

let find_entry target doc = List.find_opt (fun e -> e.target = target) doc.entries

let mount target node doc =
  assert (String.trim target <> "");
  let parent = Dom_html.document##querySelector (Js.string target) in
  let element =
    Js.Opt.get parent (fun () -> invalid_arg ("mount target not found: " ^ target))
  in
  Dom.replaceChildren element [ node_to_child node ];
  let entry = { target; element; node } in
  doc.entries <- entry :: List.filter (fun e -> e.target <> target) doc.entries;
  doc
;;

let unmount target doc =
  assert (String.trim target <> "");
  (match find_entry target doc with
   | Some e -> Dom.replaceChildren e.element []
   | None -> ());
  doc.entries <- List.filter (fun e -> e.target <> target) doc.entries;
  doc
;;

let mounted_html target doc =
  match find_entry target doc with
  | Some e -> Some (Js.to_string e.element##.innerHTML)
  | None -> None
;;

let mounts doc = List.map (fun e -> e.target, e.node) doc.entries

let unmount_all doc =
  List.iter (fun e -> Dom.replaceChildren e.element []) doc.entries;
  doc.entries <- [];
  assert (doc.entries = []);
  doc
;;

let dom_backend = { Ax_ui.mount; Ax_ui.unmount }
