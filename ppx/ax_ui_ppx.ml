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

type sse_shape =
  | Sse_record of sse_arg list
  | Sse_variant of sse_variant_ctor list

and sse_variant_ctor =
  { vname : string
  ; vevent : string
  ; vpayload : string option
  }

let sse_variant_ctor_of_decl (cd : constructor_declaration) =
  let vname = cd.pcd_name.txt in
  let vevent = String.lowercase_ascii vname in
  match cd.pcd_args with
  | Pcstr_tuple [] -> { vname; vevent; vpayload = None }
  | Pcstr_tuple [ t ] when is_string_ty t -> { vname; vevent; vpayload = Some "p" }
  | Pcstr_record _ ->
    AL.raise_errorf
      ~loc:cd.pcd_loc
      "[@@deriving ax_sse] constructor [%s] inline record payloads are not supported; \
       use no payload or a single [string] payload"
      vname
  | _ ->
    AL.raise_errorf
      ~loc:cd.pcd_loc
      "[@@deriving ax_sse] constructor [%s] needs no arguments or a single [string] \
       payload (the SSE data field)"
      vname
;;

let sse_shape_of_decl (td : type_declaration) =
  match td.ptype_kind with
  | Ptype_record lds when lds <> [] ->
    let args = List.map sse_arg_of_decl lds in
    if List.exists (fun a -> a = Sse_data) args
    then Sse_record args
    else
      AL.raise_errorf
        ~loc:td.ptype_loc
        "[@@deriving ax_sse] expects a required [data : string] field"
  | Ptype_record [] ->
    AL.raise_errorf ~loc:td.ptype_loc "[@@deriving ax_sse] expects a non-empty record"
  | Ptype_variant cds when cds <> [] ->
    Sse_variant (List.map sse_variant_ctor_of_decl cds)
  | Ptype_variant [] ->
    AL.raise_errorf ~loc:td.ptype_loc "[@@deriving ax_sse] expects a non-empty variant"
  | _ ->
    AL.raise_errorf
      ~loc:td.ptype_loc
      "[@@deriving ax_sse] expects a record or variant type"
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

let sse_of_fn_ty ~loc name =
  H.Typ.arrow
    ~loc
    Nolabel
    (H.Typ.constr ~loc (mpath [ "Ax_types"; "Sse"; "event" ] loc) [])
    (H.Typ.constr ~loc (mlid name loc) [])
;;

let sse_event_lid loc = mpath [ "Ax_types"; "Sse"; "event" ] loc

let sse_e_pat loc =
  H.Pat.constraint_
    ~loc
    (H.Pat.var ~loc (mstr "e" loc))
    (H.Typ.constr ~loc (sse_event_lid loc) [])
;;

let sse_e_id loc = mlid "e" loc

let sse_field_expr ~loc fname =
  H.Exp.field ~loc (H.Exp.ident ~loc (sse_e_id loc)) (mlid fname loc)
;;

let sse_required_expr ~loc fname =
  let vpat = mstr "v" loc in
  let vid = mlid "v" loc in
  H.Exp.match_
    ~loc
    (sse_field_expr ~loc fname)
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
                    ("ax_sse: missing required SSE field \"" ^ fname ^ "\"")) )
           ])
    ]
;;

let sse_arg_label = function
  | Sse_data -> "data"
  | Sse_event _ -> "event"
  | Sse_id _ -> "id"
  | Sse_retry _ -> "retry_ms"
;;

let gen_sse_of_fn ~loc name args =
  let arg_expr arg =
    let fname = sse_arg_label arg in
    match arg with
    | Sse_event false | Sse_id false | Sse_retry false -> sse_required_expr ~loc fname
    | _ -> sse_field_expr ~loc fname
  in
  let fields = List.map (fun arg -> mlid (sse_arg_label arg) loc, arg_expr arg) args in
  let record =
    H.Exp.constraint_
      ~loc
      (H.Exp.record ~loc fields None)
      (H.Typ.constr ~loc (mlid name loc) [])
  in
  let r_str = mstr "r" loc in
  let r_id = mlid "r" loc in
  H.Exp.fun_
    ~loc
    Nolabel
    None
    (sse_e_pat loc)
    (H.Exp.let_
       ~loc
       Nonrecursive
       [ H.Vb.mk ~loc (H.Pat.var ~loc r_str) record ]
       (H.Exp.sequence
          ~loc
          (H.Exp.assert_
             ~loc
             (eq_expr
                ~loc
                (H.Exp.field ~loc (H.Exp.ident ~loc r_id) (mlid "data" loc))
                (sse_field_expr ~loc "data")))
          (H.Exp.ident ~loc r_id)))
;;

let gen_sse_variant_of_fn ~loc ctors =
  let en_str = mstr "en" loc in
  let en_id = mlid "en" loc in
  let en_expr =
    H.Exp.match_
      ~loc
      (sse_field_expr ~loc "event")
      [ H.Exp.case
          (H.Pat.construct ~loc (mlid "Some" loc) (Some (H.Pat.var ~loc (mstr "s" loc))))
          (H.Exp.ident ~loc (mlid "s" loc))
      ; H.Exp.case
          (H.Pat.construct ~loc (mlid "None" loc) None)
          (H.Exp.constant ~loc (H.Const.string ~loc "message"))
      ]
  in
  let case c =
    let body =
      match c.vpayload with
      | Some _ ->
        H.Exp.construct ~loc (mlid c.vname loc) (Some (sse_field_expr ~loc "data"))
      | None -> H.Exp.construct ~loc (mlid c.vname loc) None
    in
    H.Exp.case (H.Pat.constant ~loc (H.Const.string ~loc c.vevent)) body
  in
  let unknown =
    H.Exp.case
      (H.Pat.var ~loc (mstr "other" loc))
      (H.Exp.apply
         ~loc
         (H.Exp.ident ~loc (mlid "invalid_arg" loc))
         [ ( Nolabel
           , H.Exp.apply
               ~loc
               (H.Exp.ident ~loc (mpath [ "Printf"; "sprintf" ] loc))
               [ ( Nolabel
                 , H.Exp.constant
                     ~loc
                     (H.Const.string ~loc "ax_sse: unknown SSE event %S") )
               ; Nolabel, H.Exp.ident ~loc (mlid "other" loc)
               ] )
         ])
  in
  H.Exp.fun_
    ~loc
    Nolabel
    None
    (sse_e_pat loc)
    (H.Exp.let_
       ~loc
       Nonrecursive
       [ H.Vb.mk ~loc (H.Pat.var ~loc en_str) en_expr ]
       (H.Exp.match_ ~loc (H.Exp.ident ~loc en_id) (List.map case ctors @ [ unknown ])))
;;

let gen_sse_variant_fn ~loc name ctors =
  let x_str = mstr "x" loc in
  let x_id = mlid "x" loc in
  let x_ty = H.Typ.constr ~loc (mlid name loc) [] in
  let sse_event = mpath [ "Ax_types"; "Sse"; "event" ] loc in
  let data_expr c =
    match c.vpayload with
    | Some p -> H.Exp.ident ~loc (mlid p loc)
    | None -> H.Exp.constant ~loc (H.Const.string ~loc "")
  in
  let case c =
    let pat =
      match c.vpayload with
      | Some p ->
        H.Pat.construct ~loc (mlid c.vname loc) (Some (H.Pat.var ~loc (mstr p loc)))
      | None -> H.Pat.construct ~loc (mlid c.vname loc) None
    in
    let app =
      H.Exp.apply
        ~loc
        (H.Exp.ident ~loc sse_event)
        [ Labelled "event", H.Exp.constant ~loc (H.Const.string ~loc c.vevent)
        ; Nolabel, data_expr c
        ]
    in
    let e_id = mlid "e" loc in
    H.Exp.case
      pat
      (H.Exp.let_
         ~loc
         Nonrecursive
         [ H.Vb.mk ~loc (H.Pat.var ~loc (mstr "e" loc)) app ]
         (H.Exp.sequence
            ~loc
            (H.Exp.assert_
               ~loc
               (eq_expr
                  ~loc
                  (H.Exp.field ~loc (H.Exp.ident ~loc e_id) (mlid "data" loc))
                  (data_expr c)))
            (H.Exp.ident ~loc e_id)))
  in
  let match_expr = H.Exp.match_ ~loc (H.Exp.ident ~loc x_id) (List.map case ctors) in
  H.Exp.fun_
    ~loc
    Nolabel
    None
    (H.Pat.constraint_ ~loc (H.Pat.var ~loc x_str) x_ty)
    match_expr
;;

let str_decl_sse td =
  let loc = td.ptype_loc in
  if td.ptype_params <> []
  then AL.raise_errorf ~loc "[@@deriving ax_sse] does not support type parameters"
  else (
    let name = td.ptype_name.txt in
    let to_fn, of_fn =
      match sse_shape_of_decl td with
      | Sse_record args -> gen_sse_fn ~loc name args, gen_sse_of_fn ~loc name args
      | Sse_variant ctors ->
        gen_sse_variant_fn ~loc name ctors, gen_sse_variant_of_fn ~loc ctors
    in
    [ H.Str.value
        ~loc
        Nonrecursive
        [ H.Vb.mk
            ~loc
            (H.Pat.var ~loc (mstr "to_sse_event" loc))
            (H.Exp.constraint_ ~loc to_fn (sse_fn_ty ~loc name))
        ]
    ; H.Str.value
        ~loc
        Nonrecursive
        [ H.Vb.mk
            ~loc
            (H.Pat.var ~loc (mstr "of_sse_event" loc))
            (H.Exp.constraint_ ~loc of_fn (sse_of_fn_ty ~loc name))
        ]
    ])
;;

let sig_decl_sse td =
  let loc = td.ptype_loc in
  let name = td.ptype_name.txt in
  [ H.Sig.value ~loc (H.Val.mk ~loc (mstr "to_sse_event" loc) (sse_fn_ty ~loc name))
  ; H.Sig.value ~loc (H.Val.mk ~loc (mstr "of_sse_event" loc) (sse_of_fn_ty ~loc name))
  ]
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

(* Stage 2: [%html {| ... |}] — static markup -> Ax_ui.node *)

type html_tree =
  | HText of string
  | HElem of string * (string * string) list * html_tree list

let html_name_start c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
let html_name_char c = html_name_start c || (c >= '0' && c <= '9') || c = '-' || c = '_'
let html_space c = c = ' ' || c = '\t' || c = '\n' || c = '\r'

let rec html_skip_ws s i =
  if i < String.length s && html_space s.[i] then html_skip_ws s (i + 1) else i
;;

let html_name s i =
  if i < String.length s && html_name_start s.[i]
  then (
    let rec go j =
      if j < String.length s && html_name_char s.[j] then go (j + 1) else j
    in
    let j = go (i + 1) in
    Some (String.sub s i (j - i), j))
  else None
;;

let html_quoted s i =
  if i >= String.length s || (s.[i] <> '"' && s.[i] <> '\'')
  then None
  else (
    let q = s.[i] in
    let rec go j =
      if j >= String.length s
      then None
      else if s.[j] = q
      then Some (String.sub s (i + 1) (j - i - 1), j + 1)
      else go (j + 1)
    in
    go (i + 1))
;;

let html_entity s i =
  let n = String.length s in
  let rec scan j name =
    if j >= n || j - i > 11
    then None
    else if s.[j] = ';'
    then (
      match name with
      | "amp" -> Some ("&", j + 1)
      | "lt" -> Some ("<", j + 1)
      | "gt" -> Some (">", j + 1)
      | "quot" -> Some ("\"", j + 1)
      | "apos" | "#39" -> Some ("'", j + 1)
      | _ -> None)
    else if s.[j] = '&'
    then None
    else scan (j + 1) (name ^ String.make 1 s.[j])
  in
  scan (i + 1) ""
;;

let html_unescape s =
  let n = String.length s in
  let buf = Buffer.create n in
  let rec go i =
    if i < n
    then
      if s.[i] = '&'
      then (
        match html_entity s i with
        | Some (txt, j) ->
          Buffer.add_string buf txt;
          go j
        | None ->
          Buffer.add_char buf '&';
          go (i + 1))
      else (
        Buffer.add_char buf s.[i];
        go (i + 1))
  in
  go 0;
  Buffer.contents buf
;;

let rec html_attrs ~loc s i acc =
  let i = html_skip_ws s i in
  if i >= String.length s
  then AL.raise_errorf ~loc "[%%html] unterminated tag: expected '>' or '/>'"
  else (
    match s.[i] with
    | '>' -> List.rev acc, i + 1, false
    | '/' when i + 1 < String.length s && s.[i + 1] = '>' -> List.rev acc, i + 2, true
    | _ when html_name_start s.[i] ->
      (match html_name s i with
       | Some (k, j) -> html_attr_value ~loc s j k acc
       | None -> assert false)
    | _ -> AL.raise_errorf ~loc "[%%html] malformed attribute in tag")

and html_attr_value ~loc s j k acc =
  let j = html_skip_ws s j in
  if j >= String.length s || s.[j] <> '='
  then AL.raise_errorf ~loc "[%%html] attribute [%s] needs =\"value\"" k
  else (
    let j = html_skip_ws s (j + 1) in
    match html_quoted s j with
    | Some (raw, k2) -> html_attrs ~loc s k2 ((k, html_unescape raw) :: acc)
    | None -> AL.raise_errorf ~loc "[%%html] attribute [%s] needs a quoted value" k)
;;

let html_at_close s i = i + 1 < String.length s && s.[i] = '<' && s.[i + 1] = '/'

let html_close_tag ~loc s i =
  let j = html_skip_ws s (i + 2) in
  match html_name s j with
  | Some (name, k) ->
    let k = html_skip_ws s k in
    if k < String.length s && s.[k] = '>'
    then name, k + 1
    else AL.raise_errorf ~loc "[%%html] malformed closing tag </%s>" name
  | None -> AL.raise_errorf ~loc "[%%html] malformed closing tag"
;;

let html_text s i =
  let n = String.length s in
  let rec go j = if j < n && s.[j] <> '<' then go (j + 1) else j in
  let j = go i in
  HText (html_unescape (String.sub s i (j - i))), j
;;

let rec html_node ~loc s i =
  if s.[i] = '<'
  then
    if i + 1 >= String.length s
    then AL.raise_errorf ~loc "[%%html] stray '<' at end of markup"
    else (
      match s.[i + 1] with
      | '/' -> AL.raise_errorf ~loc "[%%html] unexpected closing tag"
      | '!' | '?' ->
        AL.raise_errorf ~loc "[%%html] comments and declarations are not supported"
      | c when html_name_start c -> html_element ~loc s i
      | _ -> AL.raise_errorf ~loc "[%%html] malformed tag")
  else html_text s i

and html_element ~loc s i =
  match html_name s (i + 1) with
  | Some (tag, j) ->
    let attrs, j, selfclose = html_attrs ~loc s j [] in
    if selfclose
    then HElem (tag, attrs, []), j
    else (
      let children, k = html_children ~loc s j tag in
      HElem (tag, attrs, children), k)
  | None -> AL.raise_errorf ~loc "[%%html] malformed tag name"

and html_children ~loc s i tag =
  let rec loop acc j =
    if j >= String.length s
    then AL.raise_errorf ~loc "[%%html] unclosed tag <%s>" tag
    else if html_at_close s j
    then (
      let name, k = html_close_tag ~loc s j in
      if name = tag
      then List.rev acc, k
      else
        AL.raise_errorf
          ~loc
          "[%%html] mismatched closing tag </%s> (expected </%s>)"
          name
          tag)
    else (
      let nd, j2 = html_node ~loc s j in
      loop (nd :: acc) j2)
  in
  loop [] i
;;

let rec html_nodes ~loc s i =
  if i >= String.length s || html_at_close s i
  then [], i
  else (
    let nd, j = html_node ~loc s i in
    let rest, k = html_nodes ~loc s j in
    nd :: rest, k)
;;

let html_parse ~loc s =
  let nodes, i = html_nodes ~loc s 0 in
  if i < String.length s
  then AL.raise_errorf ~loc "[%%html] unmatched closing tag"
  else (
    match nodes with
    | [] -> AL.raise_errorf ~loc "[%%html] markup is empty"
    | [ nd ] -> nd
    | _ -> AL.raise_errorf ~loc "[%%html] markup must have exactly one root node")
;;

let ax_html_str ~loc s = H.Exp.constant ~loc (H.Const.string ~loc s)

let ax_html_list ~loc es =
  List.fold_right
    (fun e acc ->
       H.Exp.construct ~loc (mlid "::" loc) (Some (H.Exp.tuple ~loc [ e; acc ])))
    es
    (H.Exp.construct ~loc (mlid "[]" loc) None)
;;

let rec ax_html_expr ~loc = function
  | HText s -> ax_call ~loc [ "Ax_ui"; "text" ] [ ax_html_str ~loc s ]
  | HElem (tag, attrs, children) ->
    let kids = ax_html_list ~loc (List.map (ax_html_expr ~loc) children) in
    let base = ax_call ~loc [ "Ax_ui"; "el" ] [ ax_html_str ~loc tag; kids ] in
    List.fold_left
      (fun acc (k, v) ->
         ax_call ~loc [ "Ax_ui"; "attr" ] [ ax_html_str ~loc k; ax_html_str ~loc v; acc ])
      base
      attrs
;;

let ax_html_build ~loc tree =
  let id x = H.Exp.ident ~loc (mlid x loc) in
  let is_el =
    match tree with
    | HElem _ -> true
    | HText _ -> false
  in
  let check =
    ax_call
      ~loc
      [ "Option"; (if is_el then "is_some" else "is_none") ]
      [ ax_call ~loc [ "Ax_ui"; "tag" ] [ id "ax_html_result" ] ]
  in
  ax_let_
    ~loc
    [ "ax_html_result", ax_html_expr ~loc tree ]
    (H.Exp.sequence ~loc (H.Exp.assert_ ~loc check) (id "ax_html_result"))
;;

let ax_html_string items =
  match items with
  | [ { pstr_desc =
          Pstr_eval ({ pexp_desc = Pexp_constant (Pconst_string (s, _, _)); _ }, [])
      ; _
      }
    ] -> Some s
  | _ -> None
;;

let ax_html_bad_payload ~loc =
  AL.raise_errorf
    ~loc
    "[%%html] expects a single string literal payload, e.g. [%%html {|<h1>Title</h1>|}]"
;;

let expand_ax_html ~ctxt items =
  let loc = Expansion_context.Extension.extension_point_loc ctxt in
  match ax_html_string items with
  | Some s -> ax_html_build ~loc (html_parse ~loc s)
  | None -> ax_html_bad_payload ~loc
;;

let ax_html_extension =
  Extension.V3.declare
    "html"
    Extension.Context.expression
    Ast_pattern.(pstr (many __))
    (fun ~ctxt items -> expand_ax_html ~ctxt items)
;;

(* Stage 2: [%ax.styled style node] *)

let ax_styled_build ~loc s n =
  let id x = H.Exp.ident ~loc (mlid x loc) in
  let is_el_n = ax_call ~loc [ "Ax_ui"; "is_el" ] [ id "ax_styled_n" ] in
  let styled_call =
    ax_call ~loc [ "Ax_ui"; "with_style" ] [ id "ax_styled_s"; id "ax_styled_n" ]
  in
  let is_el_res =
    ax_call
      ~loc
      [ "Option"; "is_some" ]
      [ ax_call ~loc [ "Ax_ui"; "tag" ] [ id "ax_styled_result" ] ]
  in
  ax_let_
    ~loc
    [ "ax_styled_s", s; "ax_styled_n", n ]
    (H.Exp.sequence
       ~loc
       (H.Exp.assert_ ~loc is_el_n)
       (ax_let_
          ~loc
          [ "ax_styled_result", styled_call ]
          (H.Exp.sequence ~loc (H.Exp.assert_ ~loc is_el_res) (id "ax_styled_result"))))
;;

let ax_styled_bad_payload ~loc =
  AL.raise_errorf
    ~loc
    "[%%ax.styled] expects payload [style node] — two expressions,      e.g. \
     [%%ax.styled (Ax_style.class_ \"btn\") node]"
;;

let expand_ax_styled ~ctxt items =
  let loc = Expansion_context.Extension.extension_point_loc ctxt in
  match ax_payload_expr items with
  | Some e ->
    (match ax_spine_items e with
     | Some [ s; n ] -> ax_styled_build ~loc s n
     | _ -> ax_styled_bad_payload ~loc)
  | None -> ax_styled_bad_payload ~loc
;;

let ax_styled_extension =
  Extension.V3.declare
    "ax.styled"
    Extension.Context.expression
    Ast_pattern.(pstr (many __))
    (fun ~ctxt items -> expand_ax_styled ~ctxt items)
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
      ; Context_free.Rule.extension ax_html_extension
      ; Context_free.Rule.extension ax_styled_extension
      ]
;;
