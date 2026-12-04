open Ppxlib
open Asttypes
open Parsetree
module H = Ast_helper
module LI = Astlib.Longident
module AL = Astlib.Location

type field_kind =
  | Required
  | Optional

let mlid (s : string) (loc : AL.t) : H.lid = { txt = LI.Lident s; loc }

let mdot (m : string) (s : string) (loc : AL.t) : H.lid =
  { txt = LI.Ldot (LI.Lident m, s); loc }
;;

let mpath (segs : string list) (loc : AL.t) : H.lid =
  let rec build acc = function
    | [] -> acc
    | s :: rest -> build (LI.Ldot (acc, s)) rest
  in
  match segs with
  | [] -> assert false
  | s :: rest -> { txt = build (LI.Lident s) rest; loc }
;;

let mstr (s : string) (loc : AL.t) : H.str = { txt = s; loc }

let is_string_lid (li : LI.t) =
  match li with
  | LI.Lident "string" -> true
  | LI.Ldot (LI.Lident "Stdlib", "string") -> true
  | _ -> false
;;

let is_option_lid (li : LI.t) =
  match li with
  | LI.Lident "option" -> true
  | LI.Ldot (LI.Lident "Stdlib", "option") -> true
  | _ -> false
;;

let is_string_ty (t : core_type) =
  match t.ptyp_desc with
  | Ptyp_constr ({ txt = li; loc = _ }, []) -> is_string_lid li
  | _ -> false
;;

let is_string_option_ty (t : core_type) =
  match t.ptyp_desc with
  | Ptyp_constr ({ txt = li; loc = _ }, [ arg ]) -> is_option_lid li && is_string_ty arg
  | _ -> false
;;

let is_int_lid (li : LI.t) =
  match li with
  | LI.Lident "int" -> true
  | LI.Ldot (LI.Lident "Stdlib", "int") -> true
  | _ -> false
;;

let is_int_ty (t : core_type) =
  match t.ptyp_desc with
  | Ptyp_constr ({ txt = li; loc = _ }, []) -> is_int_lid li
  | _ -> false
;;

let is_int_option_ty (t : core_type) =
  match t.ptyp_desc with
  | Ptyp_constr ({ txt = li; loc = _ }, [ arg ]) -> is_option_lid li && is_int_ty arg
  | _ -> false
;;

let field_kind (ld : label_declaration) =
  if is_string_ty ld.pld_type
  then Required
  else if is_string_option_ty ld.pld_type
  then Optional
  else
    AL.raise_errorf
      ~loc:ld.pld_loc
      "[@@deriving ax_query] supports only [string] and [string option] fields"
;;

let classify_fields (ld : label_declaration) = ld.pld_name.txt, field_kind ld

let fields_of_decl (td : type_declaration) =
  match td.ptype_kind with
  | Ptype_record lds ->
    if lds = []
    then
      AL.raise_errorf
        ~loc:td.ptype_loc
        "[@@deriving ax_query] requires at least one field"
    else List.map classify_fields lds
  | _ ->
    AL.raise_errorf
      ~loc:td.ptype_loc
      "[@@deriving ax_query] applies only to record type declarations"
;;

let pairs_id loc = mlid "pairs" loc

let assoc_opt ~loc key pairs =
  H.Exp.apply
    ~loc
    (H.Exp.ident ~loc (mdot "List" "assoc_opt" loc))
    [ Nolabel, H.Exp.constant ~loc (H.Const.string ~loc key)
    ; Nolabel, H.Exp.ident ~loc pairs
    ]
;;

let required_expr ~loc key pairs =
  let vpat = mstr "v" loc in
  let vid = mlid "v" loc in
  H.Exp.match_
    ~loc
    (assoc_opt ~loc key pairs)
    [ H.Exp.case
        (H.Pat.construct ~loc (mlid "Some" loc) (Some (H.Pat.var ~loc vpat)))
        (H.Exp.ident ~loc vid)
    ; H.Exp.case
        (H.Pat.construct ~loc (mlid "None" loc) None)
        (H.Exp.apply
           ~loc
           (H.Exp.ident ~loc (mlid "invalid_arg" loc))
           [ ( Nolabel
             , H.Exp.constant
                 ~loc
                 (H.Const.string
                    ~loc
                    ("ax_query: missing required query key \"" ^ key ^ "\"")) )
           ])
    ]
;;

let mem_assoc ~loc key pairs =
  H.Exp.apply
    ~loc
    (H.Exp.ident ~loc (mdot "List" "mem_assoc" loc))
    [ Nolabel, H.Exp.constant ~loc (H.Const.string ~loc key)
    ; Nolabel, H.Exp.ident ~loc pairs
    ]
;;

let eq_expr ~loc l r =
  H.Exp.apply ~loc (H.Exp.ident ~loc (mlid "=" loc)) [ Nolabel, l; Nolabel, r ]
;;

let assert_field ~loc key kind var_id pairs =
  match kind with
  | Required ->
    H.Exp.assert_
      ~loc
      (eq_expr
         ~loc
         (assoc_opt ~loc key pairs)
         (H.Exp.construct ~loc (mlid "Some" loc) (Some (H.Exp.ident ~loc var_id))))
  | Optional ->
    H.Exp.assert_
      ~loc
      (H.Exp.match_
         ~loc
         (H.Exp.ident ~loc var_id)
         [ H.Exp.case
             (H.Pat.construct ~loc (mlid "Some" loc) (Some (H.Pat.any ~loc ())))
             (mem_assoc ~loc key pairs)
         ; H.Exp.case
             (H.Pat.construct ~loc (mlid "None" loc) None)
             (H.Exp.apply
                ~loc
                (H.Exp.ident ~loc (mlid "not" loc))
                [ Nolabel, mem_assoc ~loc key pairs ])
         ])
;;

let field_let ~loc key kind pairs =
  let e =
    match kind with
    | Required -> required_expr ~loc key pairs
    | Optional -> assoc_opt ~loc key pairs
  in
  H.Vb.mk ~loc (H.Pat.var ~loc (mstr key loc)) e
;;

let gen_fn ~loc fields =
  let pairs_str = mstr "pairs" loc in
  let pairs = pairs_id loc in
  let vbs = List.map (fun (key, kind) -> field_let ~loc key kind pairs) fields in
  let record_vb =
    H.Vb.mk
      ~loc
      (H.Pat.var ~loc (mstr "result" loc))
      (H.Exp.record
         ~loc
         (List.map (fun (key, _) -> mlid key loc, H.Exp.ident ~loc (mlid key loc)) fields)
         None)
  in
  let asserts =
    List.map (fun (key, kind) -> assert_field ~loc key kind (mlid key loc) pairs) fields
  in
  let ret = H.Exp.ident ~loc (mlid "result" loc) in
  let body =
    H.Exp.let_
      ~loc
      Nonrecursive
      vbs
      (H.Exp.let_
         ~loc
         Nonrecursive
         [ record_vb ]
         (List.fold_right (fun a acc -> H.Exp.sequence ~loc a acc) asserts ret))
  in
  H.Exp.fun_ ~loc Nolabel None (H.Pat.var ~loc pairs_str) body
;;

let string_ty ~loc = H.Typ.constr ~loc (mlid "string" loc) []

let pairs_ty ~loc =
  H.Typ.constr
    ~loc
    (mlid "list" loc)
    [ H.Typ.tuple ~loc [ string_ty ~loc; string_ty ~loc ] ]
;;

let query_fn_ty ~loc name =
  H.Typ.arrow ~loc Nolabel (pairs_ty ~loc) (H.Typ.constr ~loc (mlid name loc) [])
;;

let str_decl td =
  let loc = td.ptype_loc in
  if td.ptype_params <> []
  then AL.raise_errorf ~loc "[@@deriving ax_query] does not support type parameters"
  else (
    let fields = fields_of_decl td in
    [ H.Str.value
        ~loc
        Nonrecursive
        [ H.Vb.mk
            ~loc
            (H.Pat.var ~loc (mstr "of_query_pairs" loc))
            (H.Exp.constraint_
               ~loc
               (gen_fn ~loc fields)
               (query_fn_ty ~loc td.ptype_name.txt))
        ]
    ])
;;

let sig_decl td =
  let loc = td.ptype_loc in
  let ty = query_fn_ty ~loc td.ptype_name.txt in
  [ H.Sig.value ~loc (H.Val.mk ~loc (mstr "of_query_pairs" loc) ty) ]
;;

let single_decl deriver ctxt tds =
  match tds with
  | [ td ] -> td
  | td :: _ ->
    AL.raise_errorf
      ~loc:td.ptype_loc
      "[@@deriving %s] expects a single type declaration"
      deriver
  | [] ->
    Location.raise_errorf
      ~loc:(Expansion_context.Deriver.derived_item_loc ctxt)
      "[@@deriving %s] expects a single type declaration"
      deriver
;;

let str_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  str_decl (single_decl "ax_query" ctxt tds)
;;

let sig_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  sig_decl (single_decl "ax_query" ctxt tds)
;;

(* [@@deriving ax_sse] *)

type sse_arg =
  | Sse_data
  | Sse_event of bool
  | Sse_id of bool
  | Sse_retry of bool

let sse_arg_of_decl (ld : label_declaration) =
  let name = ld.pld_name.txt in
  let t = ld.pld_type in
  let opt =
    match name with
    | "event" | "id" -> is_string_option_ty t
    | "retry_ms" -> is_int_option_ty t
    | _ -> false
  in
  match name, t.ptyp_desc with
  | "data", _ when is_string_ty t -> Sse_data
  | "event", _ when is_string_ty t || is_string_option_ty t -> Sse_event opt
  | "id", _ when is_string_ty t || is_string_option_ty t -> Sse_id opt
  | "retry_ms", _ when is_int_ty t || is_int_option_ty t -> Sse_retry opt
  | _ ->
    AL.raise_errorf
      ~loc:ld.pld_loc
      "[@@deriving ax_sse] field [%s] needs type [string], [string option], [int], or \
       [int option]; [data : string] is required and [event]/[id] take string types \
       while [retry_ms] takes int types"
      name
;;

let sse_args_of_decl (td : type_declaration) =
  match td.ptype_kind with
  | Ptype_record lds when lds <> [] ->
    let args = List.map sse_arg_of_decl lds in
    if List.exists (fun a -> a = Sse_data) args
    then args
    else
      AL.raise_errorf
        ~loc:td.ptype_loc
        "[@@deriving ax_sse] expects a required [data : string] field"
  | Ptype_record [] ->
    AL.raise_errorf ~loc:td.ptype_loc "[@@deriving ax_sse] expects a non-empty record"
  | _ -> AL.raise_errorf ~loc:td.ptype_loc "[@@deriving ax_sse] expects a record type"
;;

let sse_label name opt = if opt then Asttypes.Optional name else Asttypes.Labelled name

let gen_sse_fn ~loc name args =
  let x_id = mlid "x" loc in
  let x_str = mstr "x" loc in
  let x_ty = H.Typ.constr ~loc (mlid name loc) [] in
  let field_expr fname = H.Exp.field ~loc (H.Exp.ident ~loc x_id) (mlid fname loc) in
  let labeled =
    List.filter_map
      (fun arg ->
         match arg with
         | Sse_data -> None
         | Sse_event opt -> Some (sse_label "event" opt, field_expr "event")
         | Sse_id opt -> Some (sse_label "id" opt, field_expr "id")
         | Sse_retry opt -> Some (sse_label "retry_ms" opt, field_expr "retry_ms"))
      args
  in
  let app =
    H.Exp.apply
      ~loc
      (H.Exp.ident ~loc (mpath [ "Ax_types"; "Sse"; "event" ] loc))
      (labeled @ [ Nolabel, field_expr "data" ])
  in
  let e_id = mlid "e" loc in
  let body =
    H.Exp.let_
      ~loc
      Nonrecursive
      [ H.Vb.mk ~loc (H.Pat.var ~loc (mstr "e" loc)) app ]
      (H.Exp.sequence
         ~loc
         (H.Exp.assert_
            ~loc
            (H.Exp.apply
               ~loc
               (H.Exp.ident ~loc (mlid "=" loc))
               [ Nolabel, H.Exp.field ~loc (H.Exp.ident ~loc e_id) (mlid "data" loc)
               ; Nolabel, field_expr "data"
               ]))
         (H.Exp.ident ~loc e_id))
  in
  H.Exp.fun_ ~loc Nolabel None (H.Pat.constraint_ ~loc (H.Pat.var ~loc x_str) x_ty) body
;;

let sse_fn_ty ~loc name =
  H.Typ.arrow
    ~loc
    Nolabel
    (H.Typ.constr ~loc (mlid name loc) [])
    (H.Typ.constr ~loc (mpath [ "Ax_types"; "Sse"; "event" ] loc) [])
;;

let str_decl_sse td =
  let loc = td.ptype_loc in
  if td.ptype_params <> []
  then AL.raise_errorf ~loc "[@@deriving ax_sse] does not support type parameters"
  else (
    let args = sse_args_of_decl td in
    [ H.Str.value
        ~loc
        Nonrecursive
        [ H.Vb.mk
            ~loc
            (H.Pat.var ~loc (mstr "to_sse_event" loc))
            (H.Exp.constraint_
               ~loc
               (gen_sse_fn ~loc td.ptype_name.txt args)
               (sse_fn_ty ~loc td.ptype_name.txt))
        ]
    ])
;;

let sig_decl_sse td =
  let loc = td.ptype_loc in
  let ty = sse_fn_ty ~loc td.ptype_name.txt in
  [ H.Sig.value ~loc (H.Val.mk ~loc (mstr "to_sse_event" loc) ty) ]
;;

let str_sse_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  str_decl_sse (single_decl "ax_sse" ctxt tds)
;;

let sig_sse_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  sig_decl_sse (single_decl "ax_sse" ctxt tds)
;;

(* [@@deriving ax_routes] *)

let route_ctor_name (cd : constructor_declaration) =
  match cd.pcd_args with
  | Pcstr_tuple [ m; p ] when is_string_ty m && is_string_ty p -> cd.pcd_name.txt
  | _ ->
    AL.raise_errorf
      ~loc:cd.pcd_loc
      "[@@deriving ax_routes] constructor [%s] needs payload [string * string] (method \
       name, path pattern)"
      cd.pcd_name.txt
;;

let route_ctors_of_decl (td : type_declaration) =
  match td.ptype_kind with
  | Ptype_variant cds when cds <> [] -> List.map route_ctor_name cds
  | Ptype_variant [] ->
    AL.raise_errorf ~loc:td.ptype_loc "[@@deriving ax_routes] expects a non-empty variant"
  | _ -> AL.raise_errorf ~loc:td.ptype_loc "[@@deriving ax_routes] expects a variant type"
;;

let gen_routes_fns ~loc ctors =
  let to_entry_cases =
    List.map
      (fun cname ->
         let m_str = mstr "m" loc
         and p_str = mstr "p" loc in
         let payload = H.Pat.tuple ~loc [ H.Pat.var ~loc m_str; H.Pat.var ~loc p_str ] in
         let pat =
           H.Pat.alias
             ~loc
             (H.Pat.construct ~loc (mlid cname loc) (Some payload))
             (mstr "x" loc)
         in
         let m_id = mlid "m" loc
         and p_id = mlid "p" loc
         and x_id = mlid "x" loc in
         let triple =
           H.Exp.tuple
             ~loc
             [ H.Exp.apply
                 ~loc
                 (H.Exp.ident ~loc (mpath [ "Ax_types"; "Method"; "of_string" ] loc))
                 [ Nolabel, H.Exp.ident ~loc m_id ]
             ; H.Exp.ident ~loc p_id
             ; H.Exp.ident ~loc x_id
             ]
         in
         let e_pat =
           H.Pat.tuple
             ~loc
             [ H.Pat.var ~loc (mstr "m'" loc)
             ; H.Pat.var ~loc (mstr "p'" loc)
             ; H.Pat.var ~loc (mstr "x'" loc)
             ]
         in
         let body =
           H.Exp.let_
             ~loc
             Nonrecursive
             [ H.Vb.mk ~loc e_pat triple ]
             (H.Exp.sequence
                ~loc
                (H.Exp.assert_
                   ~loc
                   (H.Exp.apply
                      ~loc
                      (H.Exp.ident ~loc (mlid "==" loc))
                      [ Nolabel, H.Exp.ident ~loc (mlid "x'" loc)
                      ; Nolabel, H.Exp.ident ~loc x_id
                      ]))
                (H.Exp.tuple
                   ~loc
                   [ H.Exp.ident ~loc (mlid "m'" loc)
                   ; H.Exp.ident ~loc (mlid "p'" loc)
                   ; H.Exp.ident ~loc (mlid "x'" loc)
                   ]))
         in
         H.Exp.case pat body)
      ctors
  in
  let to_entry = H.Exp.function_ ~loc to_entry_cases in
  let r_pat = H.Pat.var ~loc (mstr "r" loc) in
  let r_id = mlid "r" loc in
  let destructure =
    H.Pat.tuple
      ~loc
      [ H.Pat.var ~loc (mstr "m" loc); H.Pat.var ~loc (mstr "p" loc); H.Pat.any ~loc () ]
  in
  let label_body =
    H.Exp.let_
      ~loc
      Nonrecursive
      [ H.Vb.mk
          ~loc
          destructure
          (H.Exp.apply
             ~loc
             (H.Exp.ident ~loc (mlid "to_entry" loc))
             [ Nolabel, H.Exp.ident ~loc r_id ])
      ]
      (H.Exp.apply
         ~loc
         (H.Exp.ident ~loc (mpath [ "Ax_ui"; "route_label" ] loc))
         [ Nolabel, H.Exp.ident ~loc (mlid "m" loc)
         ; Nolabel, H.Exp.ident ~loc (mlid "p" loc)
         ])
  in
  let route_label = H.Exp.fun_ ~loc Nolabel None r_pat label_body in
  to_entry, route_label
;;

let str_decl_routes td =
  let loc = td.ptype_loc in
  if td.ptype_params <> []
  then AL.raise_errorf ~loc "[@@deriving ax_routes] does not support type parameters"
  else (
    let ctors = route_ctors_of_decl td in
    let to_entry, route_label = gen_routes_fns ~loc ctors in
    [ H.Str.value
        ~loc
        Nonrecursive
        [ H.Vb.mk ~loc (H.Pat.var ~loc (mstr "to_entry" loc)) to_entry ]
    ; H.Str.value
        ~loc
        Nonrecursive
        [ H.Vb.mk ~loc (H.Pat.var ~loc (mstr "route_label" loc)) route_label ]
    ])
;;

let sig_decl_routes td =
  let loc = td.ptype_loc in
  let name = mlid td.ptype_name.txt loc in
  let t_ty = H.Typ.constr ~loc name [] in
  let method_ty = H.Typ.constr ~loc (mpath [ "Ax_types"; "Method"; "t" ] loc) [] in
  let str_ty = H.Typ.constr ~loc (mlid "string" loc) [] in
  let entry_ty = H.Typ.tuple ~loc [ method_ty; str_ty; t_ty ] in
  let res_ty = H.Typ.constr ~loc (mlid "result" loc) [ str_ty; str_ty ] in
  [ H.Sig.value
      ~loc
      (H.Val.mk ~loc (mstr "to_entry" loc) (H.Typ.arrow ~loc Nolabel t_ty entry_ty))
  ; H.Sig.value
      ~loc
      (H.Val.mk ~loc (mstr "route_label" loc) (H.Typ.arrow ~loc Nolabel t_ty res_ty))
  ]
;;

let str_routes_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  str_decl_routes (single_decl "ax_routes" ctxt tds)
;;

let sig_routes_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  sig_decl_routes (single_decl "ax_routes" ctxt tds)
;;

(* Stage 2: [%ax.el tag children attrs] *)

let ax_call ~loc path args =
  H.Exp.apply
    ~loc
    (H.Exp.ident ~loc (mpath path loc))
    (List.map (fun e -> Nolabel, e) args)
;;

let ax_let_ ~loc (bindings : (string * expression) list) body =
  List.fold_right
    (fun (name, e) acc ->
       H.Exp.let_
         ~loc
         Nonrecursive
         [ H.Vb.mk ~loc (H.Pat.var ~loc (mstr name loc)) e ]
         acc)
    bindings
    body
;;

let ax_spine_items (e : expression) =
  match e.pexp_desc with
  | Pexp_apply (f, args) ->
    let all_nolabel =
      List.for_all
        (fun (lbl, _) ->
           match lbl with
           | Nolabel -> true
           | Labelled _ | Optional _ -> false)
        args
    in
    if all_nolabel then Some (f :: List.map snd args) else None
  | _ -> None
;;

let ax_el_build ~loc tag children attrs =
  let id s = H.Exp.ident ~loc (mlid s loc) in
  let attr_call =
    ax_call ~loc [ "Ax_ui"; "attr" ] [ id "ax_el_k"; id "ax_el_v"; id "ax_el_n" ]
  in
  let fold_fn =
    H.Exp.fun_
      ~loc
      Nolabel
      None
      (H.Pat.var ~loc (mstr "ax_el_n" loc))
      (H.Exp.fun_
         ~loc
         Nolabel
         None
         (H.Pat.tuple
            ~loc
            [ H.Pat.var ~loc (mstr "ax_el_k" loc); H.Pat.var ~loc (mstr "ax_el_v" loc) ])
         attr_call)
  in
  let el_call = ax_call ~loc [ "Ax_ui"; "el" ] [ id "ax_el_tag"; children ] in
  let fold_call =
    ax_call ~loc [ "List"; "fold_left" ] [ fold_fn; id "ax_el_base"; attrs ]
  in
  let is_el =
    ax_call
      ~loc
      [ "Option"; "is_some" ]
      [ ax_call ~loc [ "Ax_ui"; "tag" ] [ id "ax_el_result" ] ]
  in
  ax_let_
    ~loc
    [ "ax_el_tag", tag; "ax_el_base", el_call; "ax_el_result", fold_call ]
    (H.Exp.sequence ~loc (H.Exp.assert_ ~loc is_el) (id "ax_el_result"))
;;

let ax_payload_expr (items : structure_item list) =
  match items with
  | [ { pstr_desc = Pstr_eval (e, []); _ } ] -> Some e
  | _ -> None
;;

let ax_el_bad_payload ~loc =
  AL.raise_errorf
    ~loc
    "[%%ax.el] expects payload [tag children attrs] — three expressions,      e.g. \
     [%%ax.el \"h1\" [children] [(\"class\", \"x\")]]"
;;

let expand_ax_el ~ctxt items =
  let loc = Expansion_context.Extension.extension_point_loc ctxt in
  match ax_payload_expr items with
  | Some e ->
    (match ax_spine_items e with
     | Some [ tag; children; attrs ] -> ax_el_build ~loc tag children attrs
     | _ -> ax_el_bad_payload ~loc)
  | None -> ax_el_bad_payload ~loc
;;

let ax_el_extension =
  Extension.V3.declare
    "ax.el"
    Extension.Context.expression
    Ast_pattern.(pstr (many __))
    (fun ~ctxt items -> expand_ax_el ~ctxt items)
;;

(* Stage 2: [%ax.text s] *)

let ax_text_build ~loc s =
  let id x = H.Exp.ident ~loc (mlid x loc) in
  let is_text =
    ax_call
      ~loc
      [ "Option"; "is_none" ]
      [ ax_call ~loc [ "Ax_ui"; "tag" ] [ id "ax_text_result" ] ]
  in
  ax_let_
    ~loc
    [ "ax_text_s", s
    ; "ax_text_result", ax_call ~loc [ "Ax_ui"; "text" ] [ id "ax_text_s" ]
    ]
    (H.Exp.sequence ~loc (H.Exp.assert_ ~loc is_text) (id "ax_text_result"))
;;

let expand_ax_text ~ctxt items =
  let loc = Expansion_context.Extension.extension_point_loc ctxt in
  match items with
  | [ { pstr_desc = Pstr_eval (s, []); _ } ] -> ax_text_build ~loc s
  | _ ->
    AL.raise_errorf
      ~loc
      "[%%ax.text] expects a single string expression, e.g. [%%ax.text \"...\"]"
;;

(* Stage 2: [%ax.attr key value node] *)

let ax_attr_build ~loc k v n =
  let id x = H.Exp.ident ~loc (mlid x loc) in
  let is_el_n = ax_call ~loc [ "Ax_ui"; "is_el" ] [ id "ax_attr_n" ] in
  let attr_call =
    ax_call ~loc [ "Ax_ui"; "attr" ] [ id "ax_attr_k"; id "ax_attr_v"; id "ax_attr_n" ]
  in
  let is_el_res =
    ax_call
      ~loc
      [ "Option"; "is_some" ]
      [ ax_call ~loc [ "Ax_ui"; "tag" ] [ id "ax_attr_result" ] ]
  in
  ax_let_
    ~loc
    [ "ax_attr_k", k; "ax_attr_v", v; "ax_attr_n", n ]
    (H.Exp.sequence
       ~loc
       (H.Exp.assert_ ~loc is_el_n)
       (ax_let_
          ~loc
          [ "ax_attr_result", attr_call ]
          (H.Exp.sequence ~loc (H.Exp.assert_ ~loc is_el_res) (id "ax_attr_result"))))
;;

let ax_attr_bad_payload ~loc =
  AL.raise_errorf
    ~loc
    "[%%ax.attr] expects payload [key value node] — three expressions,      e.g. \
     [%%ax.attr \"class\" \"btn\" node]"
;;

let expand_ax_attr ~ctxt items =
  let loc = Expansion_context.Extension.extension_point_loc ctxt in
  match ax_payload_expr items with
  | Some e ->
    (match ax_spine_items e with
     | Some [ k; v; n ] -> ax_attr_build ~loc k v n
     | _ -> ax_attr_bad_payload ~loc)
  | None -> ax_attr_bad_payload ~loc
;;

let ax_attr_extension =
  Extension.V3.declare
    "ax.attr"
    Extension.Context.expression
    Ast_pattern.(pstr (many __))
    (fun ~ctxt items -> expand_ax_attr ~ctxt items)
;;

let ax_text_extension =
  Extension.V3.declare
    "ax.text"
    Extension.Context.expression
    Ast_pattern.(pstr (many __))
    (fun ~ctxt items -> expand_ax_text ~ctxt items)
;;

let () =
  ignore
    (Deriving.add
       ~str_type_decl:(Deriving.Generator.V2.make_noarg str_routes_gen)
       ~sig_type_decl:(Deriving.Generator.V2.make_noarg sig_routes_gen)
       "ax_routes")
;;

let () =
  ignore
    (Deriving.add
       ~str_type_decl:(Deriving.Generator.V2.make_noarg str_sse_gen)
       ~sig_type_decl:(Deriving.Generator.V2.make_noarg sig_sse_gen)
       "ax_sse")
;;

let () =
  ignore
    (Deriving.add
       ~str_type_decl:(Deriving.Generator.V2.make_noarg str_gen)
       ~sig_type_decl:(Deriving.Generator.V2.make_noarg sig_gen)
       "ax_query")
;;

let () =
  Driver.register_transformation
    "ax_ui_ppx"
    ~rules:
      [ Context_free.Rule.extension ax_el_extension
      ; Context_free.Rule.extension ax_text_extension
      ; Context_free.Rule.extension ax_attr_extension
      ]
;;
