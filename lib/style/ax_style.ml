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

let fnv_offset_basis = Int32.of_string "0x811c9dc5"
let fnv_prime = Int32.of_string "16777619"

let hash_string s =
  let h = ref fnv_offset_basis in
  String.iter
    (fun c ->
       h := Int32.logxor !h (Int32.of_int (Char.code c));
       h := Int32.mul !h fnv_prime)
    s;
  !h
;;

let hash_class t = "ax-" ^ Printf.sprintf "%08lx" (hash_string (canonical t))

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
