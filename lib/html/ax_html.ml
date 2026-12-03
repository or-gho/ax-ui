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

let to_response ?(status = Ax_types.Status.ok) node =
  Ax_types.Response.html ~status (render node)
;;
