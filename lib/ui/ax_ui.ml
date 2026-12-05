type t = string

let version = "0.2.0~preview"

module Mvu = Ax_ui_mvu

let create s =
  let t = String.trim s in
  assert (t <> "");
  assert (String.length t > 0);
  t
;;

let label t =
  assert (t <> "");
  t
;;

type node = Ax_html.node

let text = Ax_html.text
let el = Ax_html.el
let attr = Ax_html.attr
let set_attr = Ax_html.set_attr
let remove_attr = Ax_html.remove_attr
let render = Ax_html.render

let children node =
  match node with
  | Ax_html.Text _ -> []
  | Ax_html.El (_, _, cs) -> cs
;;

let rec leaves node =
  match children node with
  | [] -> [ node ]
  | cs -> List.concat_map leaves cs
;;

let set_children new_children node =
  match node with
  | Ax_html.Text _ -> node
  | Ax_html.El (tag, attrs, _) ->
    List.fold_left
      (fun n (name, value) -> Ax_html.attr name value n)
      (Ax_html.el tag new_children)
      attrs
;;

let map_children f node =
  match node with
  | Ax_html.Text _ -> node
  | Ax_html.El _ -> set_children (f (children node)) node
;;

let map f node =
  match node with
  | Ax_html.Text _ -> node
  | Ax_html.El (tag, attrs, children) ->
    let mapped = List.map f children in
    assert (List.length mapped = List.length children);
    List.fold_left
      (fun n (name, value) -> Ax_html.attr name value n)
      (Ax_html.el tag mapped)
      attrs
;;

let tag node =
  match node with
  | Ax_html.Text _ -> None
  | Ax_html.El (t, _, _) ->
    assert (String.length t > 0);
    Some t
;;

let is_el node = Option.is_some (tag node)

let text_of node =
  match node with
  | Ax_html.Text s -> Some s
  | Ax_html.El _ -> None
;;

let with_style s node =
  List.fold_left (fun n (name, v) -> Ax_html.attr name v n) node (Ax_style.attrs s)
;;

let render_styled_page ?(status = Ax_types.Status.ok) ~styles node =
  let css = Ax_style.stylesheet styles in
  let page =
    if css = ""
    then node
    else Ax_html.el "div" [ Ax_html.el "style" [ Ax_html.text css ]; node ]
  in
  Ax_html.to_response ~status page
;;

let rec map_deep f node =
  let node =
    match node with
    | Ax_html.Text _ -> node
    | Ax_html.El (tag, attrs, children) ->
      List.fold_left
        (fun n (name, value) -> Ax_html.attr name value n)
        (Ax_html.el tag (List.map (map_deep f) children))
        attrs
  in
  f node
;;

let mapi_deep f node =
  let next = ref 0 in
  let rec go node =
    let idx = !next in
    incr next;
    let node =
      match node with
      | Ax_html.Text _ -> node
      | Ax_html.El (tag, attrs, children) ->
        let rec collect acc = function
          | [] -> List.rev acc
          | c :: cs -> collect (go c :: acc) cs
        in
        List.fold_left
          (fun n (name, value) -> Ax_html.attr name value n)
          (Ax_html.el tag (collect [] children))
          attrs
    in
    f idx node
  in
  go node
;;

let filter_map_deep f node =
  let rec go node =
    let node =
      match node with
      | Ax_html.Text _ -> node
      | Ax_html.El (tag, attrs, children) ->
        List.fold_left
          (fun n (name, value) -> Ax_html.attr name value n)
          (Ax_html.el tag (List.filter_map go children))
          attrs
    in
    f node
  in
  match go node with
  | Some n -> n
  | None -> node
;;

let rec iter f node =
  f node;
  match node with
  | Ax_html.Text _ -> ()
  | Ax_html.El (_, _, children) -> List.iter (iter f) children
;;

let rec fold f acc node =
  let acc = f acc node in
  match node with
  | Ax_html.Text _ -> acc
  | Ax_html.El (_, _, children) -> List.fold_left (fold f) acc children
;;

let rec fold_deep f acc node =
  match node with
  | Ax_html.Text _ -> f acc node
  | Ax_html.El (_, _, children) ->
    let acc = List.fold_left (fold_deep f) acc children in
    f acc node
;;

let rec exists p node =
  if p node
  then true
  else (
    match node with
    | Ax_html.Text _ -> false
    | Ax_html.El (_, _, children) -> List.exists (exists p) children)
;;

let rec find p node =
  if p node
  then Some node
  else (
    match node with
    | Ax_html.Text _ -> None
    | Ax_html.El (_, _, children) -> List.find_map (find p) children)
;;

let rec find_all p node =
  let self = if p node then [ node ] else [] in
  match node with
  | Ax_html.Text _ -> self
  | Ax_html.El (_, _, children) -> self @ List.concat_map (find_all p) children
;;

let count p node = fold (fun acc n -> if p n then acc + 1 else acc) 0 node

let rec find_map f node =
  match f node with
  | Some v -> Some v
  | None ->
    (match node with
     | Ax_html.Text _ -> None
     | Ax_html.El (_, _, children) -> List.find_map (find_map f) children)
;;

let inner_text node =
  node
  |> fold
       (fun acc n ->
          match text_of n with
          | Some s -> s :: acc
          | None -> acc)
       []
  |> List.rev
  |> String.concat ""
;;

let inner_html node =
  match node with
  | Ax_html.Text _ -> render node
  | Ax_html.El (_, _, children) -> String.concat "" (List.map render children)
;;

let rec depth node =
  match node with
  | Ax_html.Text _ -> 1
  | Ax_html.El (_, _, children) ->
    1 + List.fold_left (fun m c -> max m (depth c)) 0 children
;;

let size node = fold (fun acc _ -> acc + 1) 0 node

let attrs node =
  match node with
  | Ax_html.Text _ -> []
  | Ax_html.El (_, a, _) -> a
;;

let get_attr name node = List.assoc_opt name (attrs node)
let class_tokens cls = cls |> String.split_on_char ' ' |> List.filter (fun t -> t <> "")

let has_class name node =
  List.exists (fun (n, v) -> n = "class" && List.mem name (class_tokens v)) (attrs node)
;;

let classes_of node =
  let tokens =
    List.concat_map
      (fun (n, v) -> if n = "class" then class_tokens v else [])
      (attrs node)
  in
  List.fold_left (fun acc t -> if List.mem t acc then acc else acc @ [ t ]) [] tokens
;;

let add_class name node =
  assert (name <> "" && not (String.contains name ' '));
  if (not (is_el node)) || has_class name node
  then node
  else set_attr "class" (String.concat " " (classes_of node @ [ name ])) node
;;

let remove_class name node =
  assert (name <> "" && not (String.contains name ' '));
  if (not (is_el node)) || not (has_class name node)
  then node
  else (
    let rest = List.filter (fun t -> t <> name) (classes_of node) in
    if rest = []
    then remove_attr "class" node
    else set_attr "class" (String.concat " " rest) node)
;;

let toggle_class name node =
  assert (name <> "" && not (String.contains name ' '));
  if has_class name node then remove_class name node else add_class name node
;;

let route_label meth pattern =
  match Ax_router.Path_pattern.compile pattern with
  | Error e -> Error e
  | Ok _ -> Ok (Ax_types.Method.to_string meth ^ " " ^ pattern)
;;

let format_routes routes =
  let rec go acc = function
    | [] -> Ok (String.concat "\n" (List.rev acc))
    | (meth, pattern) :: rest ->
      (match route_label meth pattern with
       | Error e -> Error e
       | Ok label -> go (label :: acc) rest)
  in
  go [] routes
;;

type 'a route_result =
  | Matched of 'a * Ax_router.Params.t
  | No_route
  | Method_not_allowed of Ax_types.Method.t list

type 'a routes = 'a Ax_router.Simple.t

let routes entries =
  let rec go tbl = function
    | [] -> Ok tbl
    | (meth, pattern, value) :: rest ->
      (match Ax_router.Simple.add tbl meth pattern value with
       | Ok tbl' -> go tbl' rest
       | Error e -> Error e)
  in
  go (Ax_router.Simple.create ()) entries
;;

let route_lookup tbl meth path =
  match Ax_router.Simple.lookup tbl meth path with
  | Ax_router.Simple.Match (value, params) -> Matched (value, params)
  | Ax_router.Simple.No_match -> No_route
  | Ax_router.Simple.Method_not_allowed ms -> Method_not_allowed ms
;;

let pp_route_result ?(pp_value = fun fmt _ -> Format.pp_print_string fmt "<value>") fmt r =
  match r with
  | Matched (value, params) ->
    Format.pp_print_string fmt "Matched (";
    pp_value fmt value;
    Format.pp_print_string fmt ", ";
    Ax_router.Params.pp fmt params;
    Format.pp_print_string fmt ")"
  | No_route -> Format.pp_print_string fmt "No_route"
  | Method_not_allowed ms ->
    Format.pp_print_string fmt "Method_not_allowed [";
    Format.pp_print_list
      ~pp_sep:(fun fmt () -> Format.pp_print_string fmt "; ")
      Ax_types.Method.pp
      fmt
      ms;
    Format.pp_print_string fmt "]"
;;

let route_result_to_debug_string ?(pp_value = fun _ -> "<value>") r =
  let buf = Buffer.create 64 in
  let fmt = Format.formatter_of_buffer buf in
  let ppv f v = Format.pp_print_string f (pp_value v) in
  pp_route_result ~pp_value:ppv fmt r;
  Format.pp_print_flush fmt ();
  Buffer.contents buf
;;

let route_response ?(status = Ax_types.Status.ok) ?(styles = []) ~view ~fallback result =
  match result with
  | Matched (value, params) -> render_styled_page ~status ~styles (view value params)
  | No_route ->
    render_styled_page ~status:Ax_types.Status.not_found ~styles (fallback result)
  | Method_not_allowed _ ->
    render_styled_page
      ~status:Ax_types.Status.method_not_allowed
      ~styles
      (fallback result)
;;

type dom_binding = { mutable active : bool }

type 'doc dom_backend =
  { mount : string -> node -> 'doc -> 'doc
  ; unmount : string -> 'doc -> 'doc
  }

let dom_backend =
  { mount = (fun target node doc -> Ax_dom.mount target node doc)
  ; unmount = (fun target doc -> Ax_dom.unmount target doc)
  }
;;

let bind_with backend target view s doc =
  assert (String.trim target <> "");
  let binding = { active = true } in
  let update () =
    if binding.active then doc := backend.mount target (view (Signal.get s)) !doc
  in
  update ();
  Signal.subscribe (fun _ -> update ()) s;
  binding
;;

let bind_dom target view s doc = bind_with dom_backend target view s doc
let unbind b = b.active <- false
