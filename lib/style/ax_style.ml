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

type density =
  | Compact
  | Comfortable
  | Spacious

type surface =
  | Card
  | Muted
  | Raised

type tone =
  | Neutral
  | Accent
  | Info
  | Danger
  | Success
  | Warning

type radius =
  | Sharp
  | Rounded
  | Pill

type font =
  | Sans
  | Serif
  | Mono

type scale =
  | Small
  | Medium
  | Large

type line_height =
  | Tight
  | Normal
  | Relaxed

let space_px n = string_of_int (4 * n) ^ "px"

let gap n =
  assert (n >= 0 && n <= 64);
  style [ "gap", space_px n ]
;;

let pad n =
  assert (n >= 0 && n <= 64);
  style [ "padding", space_px n ]
;;

let density = function
  | Compact -> style [ "padding", "4px 8px"; "font-size", "12px"; "line-height", "1.25" ]
  | Comfortable ->
    style [ "padding", "8px 12px"; "font-size", "14px"; "line-height", "1.5" ]
  | Spacious ->
    style [ "padding", "16px 24px"; "font-size", "16px"; "line-height", "1.6" ]
;;

let surface = function
  | Card ->
    style
      [ "background", "#ffffff"; "border", "1px solid #e5e7eb"; "border-radius", "8px" ]
  | Muted -> style [ "background", "#f9fafb"; "border", "1px solid #e5e7eb" ]
  | Raised ->
    style
      [ "background", "#ffffff"
      ; "box-shadow", "0 1px 3px rgba(0, 0, 0, 0.12)"
      ; "border-radius", "8px"
      ]
;;

let tone = function
  | Neutral -> style [ "color", "#1f2937" ]
  | Accent -> style [ "color", "#2563eb" ]
  | Info -> style [ "color", "#0284c7" ]
  | Danger -> style [ "color", "#dc2626" ]
  | Success -> style [ "color", "#16a34a" ]
  | Warning -> style [ "color", "#d97706" ]
;;

let radius = function
  | Sharp -> style [ "border-radius", "0" ]
  | Rounded -> style [ "border-radius", "8px" ]
  | Pill -> style [ "border-radius", "999px" ]
;;

let font = function
  | Sans ->
    style [ "font-family", "system-ui, -apple-system, \"Segoe UI\", Roboto, sans-serif" ]
  | Serif -> style [ "font-family", "Georgia, \"Times New Roman\", serif" ]
  | Mono ->
    style [ "font-family", "ui-monospace, SFMono-Regular, Menlo, Consolas, monospace" ]
;;

let scale = function
  | Small -> style [ "font-size", "13px" ]
  | Medium -> style [ "font-size", "15px" ]
  | Large -> style [ "font-size", "18px" ]
;;

let line_height = function
  | Tight -> style [ "line-height", "1.25" ]
  | Normal -> style [ "line-height", "1.5" ]
  | Relaxed -> style [ "line-height", "1.75" ]
;;

(* Component recipes compose the token helpers above. The preset
   functions share names with the recipe labels, so private aliases
   keep the lookups reachable inside the optional-argument bodies. *)

let density_p = density
let surface_p = surface

(* tone -> (foreground, background, border-color) for filled controls *)
let tone_scheme = function
  | Neutral -> "#1f2937", "transparent", "#d1d5db"
  | Accent -> "#ffffff", "#2563eb", "#2563eb"
  | Info -> "#ffffff", "#0284c7", "#0284c7"
  | Danger -> "#ffffff", "#dc2626", "#dc2626"
  | Success -> "#ffffff", "#16a34a", "#16a34a"
  | Warning -> "#ffffff", "#d97706", "#d97706"
;;

let button ?(density = Comfortable) ?(tone = Accent) () =
  let fg, bg, bd = tone_scheme tone in
  combine
    (style
       [ "display", "inline-flex"
       ; "align-items", "center"
       ; "justify-content", "center"
       ; "gap", "8px"
       ; "border", "1px solid " ^ bd
       ; "border-radius", "8px"
       ; "font-weight", "500"
       ; "cursor", "pointer"
       ; "user-select", "none"
       ; "color", fg
       ; "background", bg
       ])
    (density_p density)
;;

let input ?(density = Comfortable) ?(surface = Muted) () =
  combine
    (surface_p surface)
    (combine
       (density_p density)
       (style
          [ "display", "block"
          ; "width", "100%"
          ; "box-sizing", "border-box"
          ; "color", "#1f2937"
          ; "border-radius", "6px"
          ]))
;;

let badge ?(density = Compact) ?(tone = Neutral) () =
  let fg, bg, bd = tone_scheme tone in
  combine
    (style
       [ "display", "inline-flex"
       ; "align-items", "center"
       ; "border", "1px solid " ^ bd
       ; "border-radius", "999px"
       ; "font-weight", "600"
       ; "letter-spacing", "0.02em"
       ; "color", fg
       ; "background", bg
       ])
    (density_p density)
;;

(* tone -> (text, tinted background, border) for alert/banner surfaces;
   softer counterpart to [tone_scheme]'s filled-control colors. *)
let tone_soft = function
  | Neutral -> "#374151", "#f9fafb", "#e5e7eb"
  | Accent -> "#1d4ed8", "#eff6ff", "#bfdbfe"
  | Info -> "#0369a1", "#f0f9ff", "#bae6fd"
  | Danger -> "#b91c1c", "#fef2f2", "#fecaca"
  | Success -> "#15803d", "#f0fdf4", "#bbf7d0"
  | Warning -> "#b45309", "#fffbeb", "#fde68a"
;;

let pad_p = pad
let card ?(surface = Card) ?(pad = 4) () = combine (surface_p surface) (pad_p pad)

let alert ?(tone = Neutral) ?(density = Comfortable) () =
  let fg, bg, bd = tone_soft tone in
  combine
    (style
       [ "display", "flex"
       ; "align-items", "flex-start"
       ; "gap", "8px"
       ; "border", "1px solid " ^ bd
       ; "border-radius", "6px"
       ; "color", fg
       ; "background", bg
       ])
    (density_p density)
;;
