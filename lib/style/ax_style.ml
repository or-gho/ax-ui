type t =
  | Classes of string list
  | Style of (string * string) list

let has_whitespace s =
  String.exists (fun c -> c = ' ' || c = '\t' || c = '\n' || c = '\r') s
;;

let valid_class name = name <> "" && String.trim name = name && not (has_whitespace name)

let class_ name =
  assert (valid_class name);
  Classes [ name ]
;;

let classes names =
  assert (names <> []);
  List.iter (fun name -> assert (valid_class name)) names;
  Classes names
;;

let style decls =
  assert (decls <> []);
  List.iter
    (fun (prop, value) ->
       assert (String.trim prop <> "");
       assert (String.trim value <> ""))
    decls;
  Style decls
;;

let value = function
  | Classes names -> String.concat " " names
  | Style decls -> String.concat "; " (List.map (fun (prop, v) -> prop ^ ": " ^ v) decls)
;;

let attr_name = function
  | Classes _ -> "class"
  | Style _ -> "style"
;;
