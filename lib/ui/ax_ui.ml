type t = string

let version = "0.1.0"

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

type node =
  | Text of string
  | El of string * (string * string) list * node list

let text s = Text s

let el tag children =
  assert (String.length tag > 0);
  El (tag, [], children)
;;

let attr name value node =
  assert (String.trim name <> "");
  match node with
  | El (tag, attrs, children) -> El (tag, attrs @ [ name, value ], children)
  | Text _ -> assert false
;;

let escape f s =
  let b = Buffer.create (String.length s) in
  String.iter
    (fun c ->
       match f c with
       | Some e -> Buffer.add_string b e
       | None -> Buffer.add_char b c)
    s;
  Buffer.contents b
;;

let escape_text =
  escape (function
    | '&' -> Some "&amp;"
    | '<' -> Some "&lt;"
    | '>' -> Some "&gt;"
    | _ -> None)
;;

let escape_attr =
  escape (function
    | '&' -> Some "&amp;"
    | '<' -> Some "&lt;"
    | '>' -> Some "&gt;"
    | '"' -> Some "&quot;"
    | '\'' -> Some "&#39;"
    | _ -> None)
;;

let render node =
  let buf = Buffer.create 64 in
  let rec go = function
    | Text s -> Buffer.add_string buf (escape_text s)
    | El (tag, attrs, children) ->
      assert (String.length tag > 0);
      Buffer.add_char buf '<';
      Buffer.add_string buf tag;
      List.iter
        (fun (name, value) ->
           assert (String.trim name <> "");
           Buffer.add_char buf ' ';
           Buffer.add_string buf name;
           Buffer.add_string buf "=\"";
           Buffer.add_string buf (escape_attr value);
           Buffer.add_char buf '"')
        attrs;
      Buffer.add_char buf '>';
      List.iter go children;
      Buffer.add_string buf "</";
      Buffer.add_string buf tag;
      Buffer.add_char buf '>'
  in
  go node;
  Buffer.contents buf
;;

let children node =
  match node with
  | Text _ -> []
  | El (_, _, cs) -> cs
;;

let map f node =
  match node with
  | Text _ -> node
  | El (tag, attrs, children) ->
    let mapped = List.map f children in
    assert (List.length mapped = List.length children);
    El (tag, attrs, mapped)
;;

let tag node =
  match node with
  | Text _ -> None
  | El (t, _, _) ->
    assert (String.length t > 0);
    Some t
;;

let is_el node = Option.is_some (tag node)

let rec iter f node =
  f node;
  match node with
  | Text _ -> ()
  | El (_, _, children) -> List.iter (iter f) children
;;

let rec fold f acc node =
  let acc = f acc node in
  match node with
  | Text _ -> acc
  | El (_, _, children) -> List.fold_left (fold f) acc children
;;

let rec exists p node =
  if p node
  then true
  else (
    match node with
    | Text _ -> false
    | El (_, _, children) -> List.exists (exists p) children)
;;

let rec find p node =
  if p node
  then Some node
  else (
    match node with
    | Text _ -> None
    | El (_, _, children) -> List.find_map (find p) children)
;;

let attrs node =
  match node with
  | Text _ -> []
  | El (_, a, _) -> a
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
