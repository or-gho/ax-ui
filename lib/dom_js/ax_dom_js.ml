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

type listener = Dom.event_listener_id

let data_attr_name attr =
  assert (String.trim attr <> "");
  if String.starts_with ~prefix:"data-" attr then attr else "data-" ^ attr
;;

let rec find_actionable stop cur attr =
  if Js.to_bool (cur##hasAttribute (Js.string attr))
  then Some cur
  else if Js.strict_equals cur stop
  then None
  else (
    match Js.Opt.to_option cur##.parentElement with
    | Some p -> find_actionable stop p attr
    | None -> None)
;;

let on_data_action ?(event_name = "click") ~root ~attr f =
  assert (String.trim attr <> "");
  let dname = data_attr_name attr in
  let stop = (root :> Dom.element Js.t) in
  let handler (ev : Dom_html.event Js.t) =
    match Js.Opt.to_option ev##.target with
    | None -> ()
    | Some target ->
      let cur = (target :> Dom.element Js.t) in
      (match find_actionable stop cur dname with
       | None -> ()
       | Some el ->
         let v =
           Js.Opt.get (el##getAttribute (Js.string dname)) (fun () -> Js.string "")
         in
         f (Js.to_string v) ev)
  in
  Dom_html.addEventListener
    root
    (Dom_html.Event.make event_name : Dom_html.event Js.t Dom_html.Event.typ)
    (Dom_html.listener handler)
    Js._false
;;

let unlisten l = Dom_html.removeEventListener l

let css_quote s =
  let b = Buffer.create (String.length s + 2) in
  String.iter
    (fun c ->
       if c = '"' || c = '\\' then Buffer.add_char b '\\';
       Buffer.add_char b c)
    s;
  "\"" ^ Buffer.contents b ^ "\""
;;

type saved_focus =
  { selector : string
  ; selection : (int * int) option
  ; scroll_top : float
  }

let attr_string (e : Dom_html.element Js.t) name =
  match Js.Opt.to_option (e##getAttribute (Js.string name)) with
  | Some v -> Js.to_string v
  | None -> ""
;;

let selection_of (e : Dom_html.element Js.t) =
  let tag = Js.to_string e##.tagName in
  if tag = "INPUT"
  then (
    let ie = (Js.Unsafe.coerce e : Dom_html.inputElement Js.t) in
    Some (ie##.selectionStart, ie##.selectionEnd))
  else if tag = "TEXTAREA"
  then (
    let ta = (Js.Unsafe.coerce e : Dom_html.textAreaElement Js.t) in
    Some (ta##.selectionStart, ta##.selectionEnd))
  else None
;;

let focus_key (e : Dom_html.element Js.t) =
  let key = attr_string e "data-focus-key" in
  if key <> ""
  then Some ("[data-focus-key=" ^ css_quote key ^ "]")
  else (
    let id = Js.to_string e##.id in
    if id = "" then None else Some ("[id=" ^ css_quote id ^ "]"))
;;

let rec capture_focus container =
  match Js.Opt.to_option Dom_html.document##.activeElement with
  | Some ae ->
    let a = (ae :> Dom.element Js.t) in
    let c = (container :> Dom.element Js.t) in
    if within c a
    then (
      match focus_key ae with
      | Some selector ->
        Some
          { selector
          ; selection = selection_of ae
          ; scroll_top = Js.to_float container##.scrollTop
          }
      | None -> None)
    else None
  | None -> None

and within stop cur =
  Js.strict_equals cur stop
  ||
  match Js.Opt.to_option cur##.parentElement with
  | Some p -> within stop p
  | None -> false
;;

let restore_selection (e : Dom_html.element Js.t) sel =
  let tag = Js.to_string e##.tagName in
  if tag = "INPUT"
  then (
    let ie = (Js.Unsafe.coerce e : Dom_html.inputElement Js.t) in
    let s, en = sel in
    ie##setSelectionRange s en)
  else if tag = "TEXTAREA"
  then (
    let ta = (Js.Unsafe.coerce e : Dom_html.textAreaElement Js.t) in
    let s, en = sel in
    ta##setSelectionRange s en)
;;

let restore_focus container saved =
  (match Js.Opt.to_option (container##querySelector (Js.string saved.selector)) with
   | Some raw ->
     let el = (raw :> Dom_html.element Js.t) in
     el##focus;
     (match saved.selection with
      | Some sel -> restore_selection el sel
      | None -> ())
   | None -> ());
  container##.scrollTop := Js.number_of_float saved.scroll_top
;;

let resolve_element selector =
  let found = Dom_html.document##querySelector (Js.string selector) in
  Js.Opt.get found (fun () -> invalid_arg ("selector not found: " ^ selector))
;;

let child_nodes_of container =
  let nl = container##.childNodes in
  let rec collect i acc =
    if i >= nl##.length
    then List.rev acc
    else (
      match Js.Opt.to_option (nl##item i) with
      | Some n -> collect (i + 1) (n :: acc)
      | None -> collect (i + 1) acc)
  in
  collect 0 []
;;

let keyed_index dname children =
  List.fold_left
    (fun acc n ->
       match Js.Opt.to_option (Dom.CoerceTo.element n) with
       | Some el ->
         (match Js.Opt.to_option (el##getAttribute (Js.string dname)) with
          | Some v ->
            let k = Js.to_string v in
            if List.mem_assoc k acc then acc else (k, el) :: acc
          | None -> acc)
       | None -> acc)
    []
    children
;;

let sync_attrs el attrs =
  let names = el##getAttributeNames in
  let stale =
    let rec collect i acc =
      if i >= names##.length
      then List.rev acc
      else (
        match Js.Optdef.to_option (Js.array_get names i) with
        | Some js ->
          let n = Js.to_string js in
          if List.exists (fun (k, _) -> k = n) attrs
          then collect (i + 1) acc
          else collect (i + 1) (n :: acc)
        | None -> collect (i + 1) acc)
    in
    collect 0 []
  in
  List.iter (fun n -> el##removeAttribute (Js.string n)) stale;
  List.iter (fun (n, v) -> el##setAttribute (Js.string n) (Js.string v)) attrs
;;

let render_keyed dname key node =
  match node with
  | Ax_html.El _ -> Ax_html.set_attr dname key node
  | Ax_html.Text _ -> node
;;

let patch_keyed ?(preserve_focus = true) ~selector ~attr items =
  assert (String.trim selector <> "" && String.trim attr <> "");
  let dname = data_attr_name attr in
  let container = resolve_element selector in
  let saved = if preserve_focus then capture_focus container else None in
  let old_children = child_nodes_of container in
  let keyed = keyed_index dname old_children in
  let consumed = ref [] in
  let desired =
    List.map
      (fun (key, node) ->
         let node' = render_keyed dname key node in
         match node' with
         | Ax_html.El (tag, attrs, children) ->
           (match List.assoc_opt key keyed with
            | Some oe
              when String.lowercase_ascii tag
                   = String.lowercase_ascii (Js.to_string oe##.tagName) ->
              sync_attrs oe attrs;
              Dom.replaceChildren oe (List.map node_to_child children);
              consumed := (oe :> Dom.node Js.t) :: !consumed;
              Dom.node oe
            | _ -> node_to_child node')
         | Ax_html.Text _ -> node_to_child node')
      items
  in
  Dom.append container desired;
  List.iter
    (fun n ->
       if not (List.exists (fun c -> Js.strict_equals n c) !consumed)
       then Dom.removeChild container n)
    old_children;
  match saved with
  | Some s -> restore_focus container s
  | None -> ()
;;

let find_entry target doc = List.find_opt (fun e -> e.target = target) doc.entries

let mount target node doc =
  assert (String.trim target <> "");
  let parent = Dom_html.document##querySelector (Js.string target) in
  let element =
    Js.Opt.get parent (fun () -> invalid_arg ("mount target not found: " ^ target))
  in
  let saved = capture_focus element in
  Dom.replaceChildren element [ node_to_child node ];
  (match saved with
   | Some s -> restore_focus element s
   | None -> ());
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
