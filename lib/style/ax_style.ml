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

let field s = string_of_int (String.length s) ^ ":" ^ s

let canonical = function
  | Classes names -> "C" ^ String.concat "" (List.map field names)
  | Style decls ->
    "S" ^ String.concat "" (List.map (fun (prop, v) -> field prop ^ field v) decls)
;;

let hash_string s =
  let h = ref 0x811c9dc5 in
  String.iter (fun c -> h := !h lxor Char.code c * 0x01000193 land 0xFFFFFFFF) s;
  !h
;;

let hash_class t = "ax-" ^ Printf.sprintf "%08x" (hash_string (canonical t))

let rule t =
  match t with
  | Style decls ->
    let body =
      String.concat " " (List.map (fun (prop, v) -> prop ^ ": " ^ v ^ ";") decls)
    in
    "." ^ hash_class t ^ " { " ^ body ^ " }"
  | Classes _ -> assert false
;;

let stylesheet styles =
  let seen = Hashtbl.create 8 in
  let rules = ref [] in
  List.iter
    (fun t ->
       match t with
       | Classes _ -> ()
       | Style _ ->
         let key = canonical t in
         if not (Hashtbl.mem seen key)
         then (
           Hashtbl.add seen key ();
           rules := t :: !rules))
    styles;
  String.concat "\n" (List.rev_map rule !rules)
;;
