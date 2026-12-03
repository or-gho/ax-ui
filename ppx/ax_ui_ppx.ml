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

let str_decl td =
  let loc = td.ptype_loc in
  if td.ptype_params <> []
  then AL.raise_errorf ~loc "[@@deriving ax_query] does not support type parameters"
  else (
    let fields = fields_of_decl td in
    [ H.Str.value
        ~loc
        Nonrecursive
        [ H.Vb.mk ~loc (H.Pat.var ~loc (mstr "of_query_pairs" loc)) (gen_fn ~loc fields) ]
    ])
;;

let string_ty ~loc = H.Typ.constr ~loc (mlid "string" loc) []

let pairs_ty ~loc =
  H.Typ.constr
    ~loc
    (mlid "list" loc)
    [ H.Typ.tuple ~loc [ string_ty ~loc; string_ty ~loc ] ]
;;

let sig_decl td =
  let loc = td.ptype_loc in
  let ty =
    H.Typ.arrow
      ~loc
      Nolabel
      (pairs_ty ~loc)
      (H.Typ.constr ~loc (mlid td.ptype_name.txt loc) [])
  in
  [ H.Sig.value ~loc (H.Val.mk ~loc (mstr "of_query_pairs" loc) ty) ]
;;

let single_decl ctxt tds =
  match tds with
  | [ td ] -> td
  | td :: _ ->
    AL.raise_errorf
      ~loc:td.ptype_loc
      "[@@deriving ax_query] expects a single type declaration"
  | [] ->
    Location.raise_errorf
      ~loc:(Expansion_context.Deriver.derived_item_loc ctxt)
      "[@@deriving ax_query] expects a single type declaration"
;;

let str_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  str_decl (single_decl ctxt tds)
;;

let sig_gen ~ctxt ((_rf, tds) : rec_flag * type_declaration list) =
  sig_decl (single_decl ctxt tds)
;;

let () =
  ignore
    (Deriving.add
       ~str_type_decl:(Deriving.Generator.V2.make_noarg str_gen)
       ~sig_type_decl:(Deriving.Generator.V2.make_noarg sig_gen)
       "ax_query")
;;
