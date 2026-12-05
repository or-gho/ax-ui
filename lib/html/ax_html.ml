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

let set_attr name value node =
  assert (String.trim name <> "");
  match node with
  | El (tag, attrs, children) ->
    El (tag, List.filter (fun (n, _) -> n <> name) attrs @ [ name, value ], children)
  | Text _ -> assert false
;;

let remove_attr name node =
  assert (String.trim name <> "");
  match node with
  | El (tag, attrs, children) ->
    El (tag, List.filter (fun (n, _) -> n <> name) attrs, children)
  | Text _ -> assert false
;;

let escape_text c =
  match c with
  | '&' -> Some "&amp;"
  | '<' -> Some "&lt;"
  | '>' -> Some "&gt;"
  | _ -> None
;;

let escape_attr c =
  match c with
  | '&' -> Some "&amp;"
  | '<' -> Some "&lt;"
  | '>' -> Some "&gt;"
  | '"' -> Some "&quot;"
  | '\'' -> Some "&#39;"
  | _ -> None
;;

let escape_into buf escape s =
  let n = String.length s in
  let rec loop i start =
    if i = n
    then (if start < n then Buffer.add_substring buf s start (n - start))
    else (
      match escape s.[i] with
      | Some e ->
        if start < i then Buffer.add_substring buf s start (i - start);
        Buffer.add_string buf e;
        loop (i + 1) (i + 1)
      | None -> loop (i + 1) start)
  in
  loop 0 0
;;

let void_tags =
  [ "area"
  ; "base"
  ; "br"
  ; "col"
  ; "embed"
  ; "hr"
  ; "img"
  ; "input"
  ; "link"
  ; "meta"
  ; "param"
  ; "source"
  ; "track"
  ; "wbr"
  ]
;;

let is_void tag = List.mem (String.lowercase_ascii tag) void_tags

let to_buffer buf node =
  let rec go = function
    | Text s -> escape_into buf escape_text s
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
           escape_into buf escape_attr value;
           Buffer.add_char buf '"')
        attrs;
      Buffer.add_char buf '>';
      if is_void tag
      then (
        assert (children = []);
        ())
      else (
        List.iter go children;
        Buffer.add_string buf "</";
        Buffer.add_string buf tag;
        Buffer.add_char buf '>')
  in
  go node
;;

let render node =
  let buf = Buffer.create 64 in
  to_buffer buf node;
  Buffer.contents buf
;;

let to_response ?(status = Ax_types.Status.ok) node =
  Ax_types.Response.html ~status (render node)
;;
