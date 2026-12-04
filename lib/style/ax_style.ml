type t =
  | Classes of string list
  | Style of (string * string) list
  | Both of string list * (string * string) list

let has_whitespace s =
  String.exists (fun c -> c = ' ' || c = '\t' || c = '\n' || c = '\r') s
;;

let valid_class name = name <> "" && String.trim name = name && not (has_whitespace name)
let valid_decl (prop, value) = String.trim prop <> "" && String.trim value <> ""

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
  List.iter (fun decl -> assert (valid_decl decl)) decls;
  Style decls
;;

let both names decls =
  assert (names <> [] && decls <> []);
  List.iter (fun name -> assert (valid_class name)) names;
  List.iter (fun decl -> assert (valid_decl decl)) decls;
  Both (names, decls)
;;

let class_names = function
  | Classes names -> names
  | Both (names, _) -> names
  | Style _ -> []
;;

let decl_pairs = function
  | Style decls -> decls
  | Both (_, decls) -> decls
  | Classes _ -> []
;;

let dedup xs =
  let seen = Hashtbl.create 8 in
  List.filter
    (fun x ->
       if Hashtbl.mem seen x
       then false
       else (
         Hashtbl.add seen x ();
         true))
    xs
;;

let combine a b =
  let names = dedup (class_names a @ class_names b) in
  let decls = decl_pairs a @ decl_pairs b in
  match names, decls with
  | [], [] -> assert false
  | _, [] -> Classes names
  | [], _ -> Style decls
  | _ -> both names decls
;;

let add_class name t = combine t (class_ name)
let add_decl prop v t = combine t (style [ prop, v ])

let decl_string decls =
  String.concat "; " (List.map (fun (prop, v) -> prop ^ ": " ^ v) decls)
;;

let attrs = function
  | Classes names -> [ "class", String.concat " " names ]
  | Style decls -> [ "style", decl_string decls ]
  | Both (names, decls) ->
    [ "class", String.concat " " names; "style", decl_string decls ]
;;

let attr_name t = fst (List.hd (attrs t))
let value t = snd (List.hd (attrs t))
let field s = string_of_int (String.length s) ^ ":" ^ s

let canonical = function
  | Classes names -> "C" ^ String.concat "" (List.map field names)
  | Style decls ->
    "S" ^ String.concat "" (List.map (fun (prop, v) -> field prop ^ field v) decls)
  | Both (names, decls) ->
    "BC"
    ^ String.concat "" (List.map field names)
    ^ "S"
    ^ String.concat "" (List.map (fun (prop, v) -> field prop ^ field v) decls)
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

let decls_of = function
  | Style decls -> Some decls
  | Both (_, decls) -> Some decls
  | Classes _ -> None
;;

let rule t =
  match decls_of t with
  | Some decls ->
    let body =
      String.concat " " (List.map (fun (prop, v) -> prop ^ ": " ^ v ^ ";") decls)
    in
    "." ^ hash_class t ^ " { " ^ body ^ " }"
  | None -> assert false
;;

let stylesheet styles =
  let seen = Hashtbl.create 8 in
  let rules = ref [] in
  List.iter
    (fun t ->
       match decls_of t with
       | None -> ()
       | Some _ ->
         let key = canonical t in
         if not (Hashtbl.mem seen key)
         then (
           Hashtbl.add seen key ();
           rules := t :: !rules))
    styles;
  String.concat "\n" (List.rev_map rule !rules)
;;
