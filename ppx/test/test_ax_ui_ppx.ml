module Query = struct
  type filters =
    { q : string
    ; page : string option
    ; sort : string option
    }
  [@@deriving ax_query]
end

module Single = struct
  type route = { path : string } [@@deriving ax_query]
end

let show_filters { Query.q; page; sort } =
  let opt = function
    | Some s -> "Some " ^ String.escaped s
    | None -> "None"
  in
  Printf.sprintf "q=%s page=%s sort=%s" (String.escaped q) (opt page) (opt sort)
;;

let%expect_test "ax_query parses required and optional fields" =
  print_endline
    (show_filters (Query.of_query_pairs [ "q", "rust"; "page", "2"; "sort", "new" ]));
  [%expect {| q=rust page=Some 2 sort=Some new |}]
;;

let%expect_test "ax_query missing optional keys yield None" =
  print_endline (show_filters (Query.of_query_pairs [ "q", "x" ]));
  [%expect {| q=x page=None sort=None |}]
;;

let%expect_test "ax_query missing required key raises" =
  (try
     ignore (Query.of_query_pairs [ "page", "1" ]);
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  [%expect {| ax_query: missing required query key "q" |}]
;;

let%expect_test "ax_query duplicate keys first match wins" =
  print_endline
    (show_filters
       (Query.of_query_pairs [ "q", "first"; "q", "second"; "page", "1"; "page", "2" ]));
  [%expect {| q=first page=Some 1 sort=None |}]
;;

let%expect_test "ax_query unknown keys ignored" =
  print_endline (show_filters (Query.of_query_pairs [ "q", "x"; "bogus", "y" ]));
  [%expect {| q=x page=None sort=None |}]
;;

let%expect_test "ax_query empty value preserved verbatim" =
  print_endline (show_filters (Query.of_query_pairs [ "q", "" ]));
  [%expect {| q= page=None sort=None |}]
;;

let%expect_test "ax_query all-required record" =
  print_endline (Single.of_query_pairs [ "path", "/a" ]).Single.path;
  [%expect {| /a |}]
;;

module type Query_sig = sig
  type filters =
    { q : string
    ; page : string option
    }
  [@@deriving ax_query]
end

module Sig_impl : Query_sig = struct
  type filters =
    { q : string
    ; page : string option
    }
  [@@deriving ax_query]
end

let show_sig_filters { Sig_impl.q; page } =
  let opt = function
    | Some s -> "Some " ^ s
    | None -> "None"
  in
  Printf.sprintf "q=%s page=%s" q (opt page)
;;

let%expect_test "ax_query signature context emits of_query_pairs" =
  print_endline (show_sig_filters (Sig_impl.of_query_pairs [ "q", "sig"; "page", "3" ]));
  [%expect {| q=sig page=Some 3 |}]
;;

module Sse_msg = struct
  type msg =
    { data : string
    ; event : string option
    ; id : string option
    ; retry_ms : int option
    }
  [@@deriving ax_sse]
end

let show_sse e = Ax_types.Sse.to_debug_string e

let%expect_test "ax_sse full optional fields" =
  print_endline
    (show_sse
       (Sse_msg.to_sse_event
          { Sse_msg.data = "hello\nworld"
          ; event = Some "tick"
          ; id = Some "42"
          ; retry_ms = Some 250
          }));
  [%expect
    {| Sse.event ~data:"hello\nworld" ~event:Some "tick" ~id:Some "42" ~retry_ms:250 |}]
;;

let%expect_test "ax_sse data only" =
  print_endline
    (show_sse
       (Sse_msg.to_sse_event
          { Sse_msg.data = "ping"; event = None; id = None; retry_ms = None }));
  [%expect {| Sse.event ~data:"ping" ~event:None ~id:None ~retry_ms:None |}]
;;

module Sse_fixed = struct
  type alert =
    { data : string
    ; event : string
    ; retry_ms : int
    }
  [@@deriving ax_sse]
end

let%expect_test "ax_sse non-option event and retry_ms" =
  print_endline
    (show_sse
       (Sse_fixed.to_sse_event
          { Sse_fixed.data = "disk"; event = "alert"; retry_ms = 1000 }));
  [%expect {| Sse.event ~data:"disk" ~event:Some "alert" ~id:None ~retry_ms:1000 |}]
;;

module type Sse_sig = sig
  type evt =
    { data : string
    ; event : string option
    }
  [@@deriving ax_sse]
end

module Sse_sig_impl : Sse_sig = struct
  type evt =
    { data : string
    ; event : string option
    }
  [@@deriving ax_sse]
end

let%expect_test "ax_sse signature context emits to_sse_event" =
  print_endline
    (show_sse
       (Sse_sig_impl.to_sse_event { Sse_sig_impl.data = "sig"; event = Some "sse" }));
  [%expect {| Sse.event ~data:"sig" ~event:Some "sse" ~id:None ~retry_ms:None |}]
;;

let%expect_test "ax_sse rejects newline in event name" =
  (try
     ignore
       (Sse_msg.to_sse_event
          { Sse_msg.data = "x"; event = Some "bad\nevent"; id = None; retry_ms = None });
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  [%expect {| Sse.event: event must not contain CR, LF, or NUL |}]
;;

let%expect_test "ax_sse rejects NUL in id" =
  (try
     ignore
       (Sse_msg.to_sse_event
          { Sse_msg.data = "x"; event = None; id = Some "a\x00b"; retry_ms = None });
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  [%expect {| Sse.event: id must not contain CR, LF, or NUL |}]
;;

let%expect_test "ax_sse rejects negative retry_ms" =
  (try
     ignore
       (Sse_msg.to_sse_event
          { Sse_msg.data = "x"; event = None; id = None; retry_ms = Some (-1) });
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  [%expect {| Sse.event: retry_ms must be >= 0 |}]
;;

module Sse_evt = struct
  type t =
    | Started of string
    | StepComplete of string
    | Done
  [@@deriving ax_sse]
end

let%expect_test "ax_sse variant constructors map to events" =
  print_endline (show_sse (Sse_evt.to_sse_event (Sse_evt.Started "api-1")));
  print_endline (show_sse (Sse_evt.to_sse_event (Sse_evt.StepComplete "halfway")));
  print_endline (show_sse (Sse_evt.to_sse_event Sse_evt.Done));
  [%expect
    {|
    Sse.event ~data:"api-1" ~event:Some "started" ~id:None ~retry_ms:None
    Sse.event ~data:"halfway" ~event:Some "stepcomplete" ~id:None ~retry_ms:None
    Sse.event ~data:"" ~event:Some "done" ~id:None ~retry_ms:None
    |}]
;;

let show_sse_msg m =
  let opt = function
    | Some s -> s
    | None -> "-"
  in
  Printf.printf
    "data=%S event=%s id=%s retry=%s\n"
    m.Sse_msg.data
    (opt m.Sse_msg.event)
    (opt m.Sse_msg.id)
    (match m.Sse_msg.retry_ms with
     | Some n -> string_of_int n
     | None -> "-")
;;

let%expect_test "ax_sse record of_sse_event round-trips" =
  let ev = Ax_types.Sse.event ~event:"tick" ~id:"42" ~retry_ms:250 "hello\nworld" in
  show_sse_msg (Sse_msg.of_sse_event ev);
  let ev2 = Ax_types.Sse.event "bare" in
  show_sse_msg (Sse_msg.of_sse_event ev2);
  [%expect
    {|
    data="hello\nworld" event=tick id=42 retry=250
    data="bare" event=- id=- retry=-
    |}]
;;

let%expect_test "ax_sse record of_sse_event requires non-option fields" =
  (try
     ignore (Sse_fixed.of_sse_event (Ax_types.Sse.event ~event:"alert" ~retry_ms:5 "x"));
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  (try
     ignore (Sse_fixed.of_sse_event (Ax_types.Sse.event ~retry_ms:5 "x"));
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  [%expect
    {|
    no error
    ax_sse: missing required SSE field "event"
    |}]
;;

let show_evt v =
  match v with
  | Sse_evt.Started p -> "Started " ^ p
  | Sse_evt.StepComplete p -> "StepComplete " ^ p
  | Sse_evt.Done -> "Done"
;;

let%expect_test "ax_sse variant of_sse_event decodes by event name" =
  print_endline
    (show_evt (Sse_evt.of_sse_event (Ax_types.Sse.event ~event:"started" "api-9")));
  print_endline
    (show_evt (Sse_evt.of_sse_event (Ax_types.Sse.event ~event:"stepcomplete" "half")));
  print_endline
    (show_evt (Sse_evt.of_sse_event (Ax_types.Sse.event ~event:"done" "ignored")));
  [%expect
    {|
    Started api-9
    StepComplete half
    Done
    |}]
;;

let%expect_test "ax_sse variant of_sse_event rejects unknown events" =
  (try
     ignore (Sse_evt.of_sse_event (Ax_types.Sse.event ~event:"bogus" "x"));
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  (try
     ignore (Sse_evt.of_sse_event (Ax_types.Sse.event "x"));
     print_endline "no error"
   with
   | Invalid_argument m -> print_endline m);
  [%expect
    {|
    ax_sse: unknown SSE event "bogus"
    ax_sse: unknown SSE event "message"
    |}]
;;

let file_contains file needle =
  let ic = open_in_bin file in
  let len = in_channel_length ic in
  let buf = really_input_string ic len in
  close_in ic;
  let n = String.length needle in
  let rec scan i = i + n <= len && (String.sub buf i n = needle || scan (i + 1)) in
  len >= n && scan 0
;;

let ppx_in_dir dir =
  if Sys.file_exists dir
  then
    Array.to_list (Sys.readdir dir)
    |> List.filter_map (fun h ->
      let exe = Filename.concat (Filename.concat dir h) "ppx.exe" in
      if Sys.file_exists exe && file_contains exe "ax_ui_ppx" then Some exe else None)
  else []
;;

let ppx_mtime exe = (Unix.LargeFile.stat exe).Unix.LargeFile.st_mtime

let ppx_newest = function
  | [] -> invalid_arg "ppx_newest"
  | hd :: tl ->
    List.fold_left (fun a b -> if ppx_mtime b > ppx_mtime a then b else a) hd tl
;;

let ppx_driver () =
  let rec search acc = function
    | [] ->
      (match acc with
       | [] ->
         let env name =
           try Sys.getenv name with
           | Not_found -> "<unset>"
         in
         failwith
           (Printf.sprintf
              "ppx driver not found; cwd=%s DUNE_BUILD_DIR=%s PWD=%s"
              (Sys.getcwd ())
              (env "DUNE_BUILD_DIR")
              (env "PWD"))
       | exes -> ppx_newest exes)
    | pre :: rest ->
      let dirs =
        [ Filename.concat pre ".ppx"
        ; Filename.concat (Filename.concat pre "default") ".ppx"
        ]
      in
      search (List.concat_map ppx_in_dir dirs @ acc) rest
  in
  search
    []
    [ ""
    ; "."
    ; ".."
    ; "../.."
    ; "../../.."
    ; "../../../.."
    ; "../../../../.."
    ; "../../../../../.."
    ; "../../../../../../.."
    ]
;;

let ppx_reject name src =
  let ml = name ^ ".ml" in
  let err = name ^ ".err" in
  let oc = open_out ml in
  output_string oc src;
  close_out oc;
  let cmd = Printf.sprintf "%s -impl %s -null 2> %s" (ppx_driver ()) ml err in
  ignore (Sys.command cmd);
  let ic = open_in err in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  if s = "" then failwith ("ppx_reject: empty stderr for " ^ name);
  print_string s
;;

let%expect_test "derivers reject invalid declarations" =
  let cases =
    [ "ax_query_nonrecord", "type t = int [@@deriving ax_query]\n"
    ; "ax_query_params", "type 'a t = { x : string } [@@deriving ax_query]\n"
    ; "ax_query_bad_field", "type t = { x : int } [@@deriving ax_query]\n"
    ; ( "ax_query_multidecl"
      , "type a = { x : string } and b = { y : string } [@@deriving ax_query]\n" )
    ; "ax_sse_nonrecord", "type t = int [@@deriving ax_sse]\n"
    ; "ax_sse_params", "type 'a t = { data : string } [@@deriving ax_sse]\n"
    ; "ax_sse_no_data", "type t = { event : string option } [@@deriving ax_sse]\n"
    ; ( "ax_sse_bad_field"
      , "type t = { data : string; retry_ms : string } [@@deriving ax_sse]\n" )
    ; "ax_sse_variant_bad_payload", "type t = A of int [@@deriving ax_sse]\n"
    ; "ax_sse_variant_tuple", "type t = A of string * string [@@deriving ax_sse]\n"
    ; "ax_sse_variant_record", "type t = A of { data : string } [@@deriving ax_sse]\n"
    ; "ax_routes_nonvariant", "type t = { x : string } [@@deriving ax_routes]\n"
    ; "ax_routes_const_ctor", "type t = A | B [@@deriving ax_routes]\n"
    ; "ax_routes_bad_payload", "type t = A of int * string [@@deriving ax_routes]\n"
    ; "ax_routes_arity", "type t = A of string [@@deriving ax_routes]\n"
    ; ( "ax_routes_record_payload"
      , "type t = A of { m : string; p : string } [@@deriving ax_routes]\n" )
    ; "ax_el_no_args", "let x = [%ax.el \"h1\"];;\n"
    ; "ax_el_one_arg", "let x = [%ax.el \"h1\" []];;\n"
    ; "ax_el_four_args", "let x = [%ax.el \"h1\" [] [] []];;\n"
    ; "ax_el_labeled", "let x = [%ax.el \"h1\" ~a:1 []];;\n"
    ; "ax_text_empty", "let x = [%ax.text];;\n"
    ; "ax_text_two_items", "let x = [%ax.text \"a\";; \"b\"];;\n"
    ; "ax_el_type_item", "let x = [%ax.el type t = int];;\n"
    ; "ax_text_type_item", "let x = [%ax.text type t = int];;\n"
    ; "ax_attr_two_args", "let x = [%ax.attr \"a\" \"b\"];;\n"
    ; "ax_attr_four_args", "let x = [%ax.attr \"a\" \"b\" c d];;\n"
    ; "ax_attr_labeled", "let x = [%ax.attr \"a\" ~k:\"b\" c];;\n"
    ; "ax_attr_type_item", "let x = [%ax.attr type t = int];;\n"
    ; "ax_html_empty", "let x = [%html \"\"];;\n"
    ; "ax_html_two_items", "let x = [%html \"a\";; \"b\"];;\n"
    ; "ax_html_nonstring", "let x = [%html 42];;\n"
    ; "ax_html_expr", "let x = [%html \"a\" ^ \"b\"];;\n"
    ; "ax_html_type_item", "let x = [%html type t = int];;\n"
    ; "ax_html_unclosed", "let x = [%html {|<div>x|}];;\n"
    ; "ax_html_mismatch", "let x = [%html {|<div></span>|}];;\n"
    ; "ax_html_multiroot", "let x = [%html {|a<b>x</b>|}];;\n"
    ; "ax_html_bad_attr", "let x = [%html {|<div class=x>y</div>|}];;\n"
    ; "ax_html_comment", "let x = [%html {|<div><!-- c -->x</div>|}];;\n"
    ; "ax_styled_one_arg", "let x = [%ax.styled s];;\n"
    ; "ax_styled_three_args", "let x = [%ax.styled s n extra];;\n"
    ; "ax_styled_labeled", "let x = [%ax.styled s ~n:node];;\n"
    ; "ax_styled_type_item", "let x = [%ax.styled type t = int];;\n"
    ]
  in
  List.iter
    (fun (name, src) ->
       print_endline ("### " ^ name);
       ppx_reject name src)
    cases;
  [%expect
    {xxx|
    ### ax_query_nonrecord
    File "ax_query_nonrecord.ml", line 1, characters 0-34:
    1 | type t = int [@@deriving ax_query]
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_query] applies only to record type declarations
    ### ax_query_params
    File "ax_query_params.ml", line 1, characters 0-48:
    1 | type 'a t = { x : string } [@@deriving ax_query]
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_query] does not support type parameters
    ### ax_query_bad_field
    File "ax_query_bad_field.ml", line 1, characters 11-18:
    1 | type t = { x : int } [@@deriving ax_query]
                   ^^^^^^^
    Error: [@deriving ax_query] supports only [string] and [string option] fields
    ### ax_query_multidecl
    File "ax_query_multidecl.ml", line 1, characters 0-23:
    1 | type a = { x : string } and b = { y : string } [@@deriving ax_query]
        ^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_query] expects a single type declaration
    ### ax_sse_nonrecord
    File "ax_sse_nonrecord.ml", line 1, characters 0-32:
    1 | type t = int [@@deriving ax_sse]
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_sse] expects a record or variant type
    ### ax_sse_params
    File "ax_sse_params.ml", line 1, characters 0-49:
    1 | type 'a t = { data : string } [@@deriving ax_sse]
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_sse] does not support type parameters
    ### ax_sse_no_data
    File "ax_sse_no_data.ml", line 1, characters 0-54:
    1 | type t = { event : string option } [@@deriving ax_sse]
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_sse] expects a required [data : string] field
    ### ax_sse_bad_field
    File "ax_sse_bad_field.ml", line 1, characters 26-43:
    1 | type t = { data : string; retry_ms : string } [@@deriving ax_sse]
                                  ^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_sse] field [retry_ms] needs type [string], [string option], [int], or [int option]; [data : string] is required and [event]/[id] take string types while [retry_ms] takes int types
    ### ax_sse_variant_bad_payload
    File "ax_sse_variant_bad_payload.ml", line 1, characters 9-17:
    1 | type t = A of int [@@deriving ax_sse]
                 ^^^^^^^^
    Error: [@deriving ax_sse] constructor [A] needs no arguments or a single [string] payload (the SSE data field)
    ### ax_sse_variant_tuple
    File "ax_sse_variant_tuple.ml", line 1, characters 9-29:
    1 | type t = A of string * string [@@deriving ax_sse]
                 ^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_sse] constructor [A] needs no arguments or a single [string] payload (the SSE data field)
    ### ax_sse_variant_record
    File "ax_sse_variant_record.ml", line 1, characters 9-31:
    1 | type t = A of { data : string } [@@deriving ax_sse]
                 ^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_sse] constructor [A] inline record payloads are not supported; use no payload or a single [string] payload
    ### ax_routes_nonvariant
    File "ax_routes_nonvariant.ml", line 1, characters 0-46:
    1 | type t = { x : string } [@@deriving ax_routes]
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_routes] expects a variant type
    ### ax_routes_const_ctor
    File "ax_routes_const_ctor.ml", line 1, characters 9-10:
    1 | type t = A | B [@@deriving ax_routes]
                 ^
    Error: [@deriving ax_routes] constructor [A] needs payload [string * string] (method name, path pattern)
    ### ax_routes_bad_payload
    File "ax_routes_bad_payload.ml", line 1, characters 9-26:
    1 | type t = A of int * string [@@deriving ax_routes]
                 ^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_routes] constructor [A] needs payload [string * string] (method name, path pattern)
    ### ax_routes_arity
    File "ax_routes_arity.ml", line 1, characters 9-20:
    1 | type t = A of string [@@deriving ax_routes]
                 ^^^^^^^^^^^
    Error: [@deriving ax_routes] constructor [A] needs payload [string * string] (method name, path pattern)
    ### ax_routes_record_payload
    File "ax_routes_record_payload.ml", line 1, characters 9-40:
    1 | type t = A of { m : string; p : string } [@@deriving ax_routes]
                 ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [@deriving ax_routes] constructor [A] needs payload [string * string] (method name, path pattern)
    ### ax_el_no_args
    File "ax_el_no_args.ml", line 1, characters 8-21:
    1 | let x = [%ax.el "h1"];;
                ^^^^^^^^^^^^^
    Error: [%ax.el] expects payload [tag children attrs] — three expressions,      e.g. [%ax.el "h1" [children] [("class", "x")]]
    ### ax_el_one_arg
    File "ax_el_one_arg.ml", line 1, characters 8-24:
    1 | let x = [%ax.el "h1" []];;
                ^^^^^^^^^^^^^^^^
    Error: [%ax.el] expects payload [tag children attrs] — three expressions,      e.g. [%ax.el "h1" [children] [("class", "x")]]
    ### ax_el_four_args
    File "ax_el_four_args.ml", line 1, characters 8-30:
    1 | let x = [%ax.el "h1" [] [] []];;
                ^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.el] expects payload [tag children attrs] — three expressions,      e.g. [%ax.el "h1" [children] [("class", "x")]]
    ### ax_el_labeled
    File "ax_el_labeled.ml", line 1, characters 8-29:
    1 | let x = [%ax.el "h1" ~a:1 []];;
                ^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.el] expects payload [tag children attrs] — three expressions,      e.g. [%ax.el "h1" [children] [("class", "x")]]
    ### ax_text_empty
    File "ax_text_empty.ml", line 1, characters 8-18:
    1 | let x = [%ax.text];;
                ^^^^^^^^^^
    Error: [%ax.text] expects a single string expression, e.g. [%ax.text "..."]
    ### ax_text_two_items
    File "ax_text_two_items.ml", line 1, characters 8-28:
    1 | let x = [%ax.text "a";; "b"];;
                ^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.text] expects a single string expression, e.g. [%ax.text "..."]
    ### ax_el_type_item
    File "ax_el_type_item.ml", line 1, characters 8-29:
    1 | let x = [%ax.el type t = int];;
                ^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.el] expects payload [tag children attrs] — three expressions,      e.g. [%ax.el "h1" [children] [("class", "x")]]
    ### ax_text_type_item
    File "ax_text_type_item.ml", line 1, characters 8-31:
    1 | let x = [%ax.text type t = int];;
                ^^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.text] expects a single string expression, e.g. [%ax.text "..."]
    ### ax_attr_two_args
    File "ax_attr_two_args.ml", line 1, characters 8-26:
    1 | let x = [%ax.attr "a" "b"];;
                ^^^^^^^^^^^^^^^^^^
    Error: [%ax.attr] expects payload [key value node] — three expressions,      e.g. [%ax.attr "class" "btn" node]
    ### ax_attr_four_args
    File "ax_attr_four_args.ml", line 1, characters 8-30:
    1 | let x = [%ax.attr "a" "b" c d];;
                ^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.attr] expects payload [key value node] — three expressions,      e.g. [%ax.attr "class" "btn" node]
    ### ax_attr_labeled
    File "ax_attr_labeled.ml", line 1, characters 8-31:
    1 | let x = [%ax.attr "a" ~k:"b" c];;
                ^^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.attr] expects payload [key value node] — three expressions,      e.g. [%ax.attr "class" "btn" node]
    ### ax_attr_type_item
    File "ax_attr_type_item.ml", line 1, characters 8-31:
    1 | let x = [%ax.attr type t = int];;
                ^^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.attr] expects payload [key value node] — three expressions,      e.g. [%ax.attr "class" "btn" node]
    ### ax_html_empty
    File "ax_html_empty.ml", line 1, characters 8-18:
    1 | let x = [%html ""];;
                ^^^^^^^^^^
    Error: [%html] markup is empty
    ### ax_html_two_items
    File "ax_html_two_items.ml", line 1, characters 8-25:
    1 | let x = [%html "a";; "b"];;
                ^^^^^^^^^^^^^^^^^
    Error: [%html] expects a single string literal payload, e.g. [%html {|<h1>Title</h1>|}]
    ### ax_html_nonstring
    File "ax_html_nonstring.ml", line 1, characters 8-18:
    1 | let x = [%html 42];;
                ^^^^^^^^^^
    Error: [%html] expects a single string literal payload, e.g. [%html {|<h1>Title</h1>|}]
    ### ax_html_expr
    File "ax_html_expr.ml", line 1, characters 8-25:
    1 | let x = [%html "a" ^ "b"];;
                ^^^^^^^^^^^^^^^^^
    Error: [%html] expects a single string literal payload, e.g. [%html {|<h1>Title</h1>|}]
    ### ax_html_type_item
    File "ax_html_type_item.ml", line 1, characters 8-28:
    1 | let x = [%html type t = int];;
                ^^^^^^^^^^^^^^^^^^^^
    Error: [%html] expects a single string literal payload, e.g. [%html {|<h1>Title</h1>|}]
    ### ax_html_unclosed
    File "ax_html_unclosed.ml", line 1, characters 8-26:
    1 | let x = [%html {|<div>x|}];;
                ^^^^^^^^^^^^^^^^^^
    Error: [%html] unclosed tag <div>
    ### ax_html_mismatch
    File "ax_html_mismatch.ml", line 1, characters 8-32:
    1 | let x = [%html {|<div></span>|}];;
                ^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [%html] mismatched closing tag </span> (expected </div>)
    ### ax_html_multiroot
    File "ax_html_multiroot.ml", line 1, characters 8-29:
    1 | let x = [%html {|a<b>x</b>|}];;
                ^^^^^^^^^^^^^^^^^^^^^
    Error: [%html] markup must have exactly one root node
    ### ax_html_bad_attr
    File "ax_html_bad_attr.ml", line 1, characters 8-40:
    1 | let x = [%html {|<div class=x>y</div>|}];;
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [%html] attribute [class] needs a quoted value
    ### ax_html_comment
    File "ax_html_comment.ml", line 1, characters 8-42:
    1 | let x = [%html {|<div><!-- c -->x</div>|}];;
                ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [%html] comments and declarations are not supported
    ### ax_styled_one_arg
    File "ax_styled_one_arg.ml", line 1, characters 8-22:
    1 | let x = [%ax.styled s];;
                ^^^^^^^^^^^^^^
    Error: [%ax.styled] expects payload [style node] — two expressions,      e.g. [%ax.styled (Ax_style.class_ "btn") node]
    ### ax_styled_three_args
    File "ax_styled_three_args.ml", line 1, characters 8-30:
    1 | let x = [%ax.styled s n extra];;
                ^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.styled] expects payload [style node] — two expressions,      e.g. [%ax.styled (Ax_style.class_ "btn") node]
    ### ax_styled_labeled
    File "ax_styled_labeled.ml", line 1, characters 8-30:
    1 | let x = [%ax.styled s ~n:node];;
                ^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.styled] expects payload [style node] — two expressions,      e.g. [%ax.styled (Ax_style.class_ "btn") node]
    ### ax_styled_type_item
    File "ax_styled_type_item.ml", line 1, characters 8-33:
    1 | let x = [%ax.styled type t = int];;
                ^^^^^^^^^^^^^^^^^^^^^^^^^
    Error: [%ax.styled] expects payload [style node] — two expressions,      e.g. [%ax.styled (Ax_style.class_ "btn") node]
    |xxx}]
;;

module Pages = struct
  type route =
    | Home of string * string
    | User of string * string
    | Create of string * string
  [@@deriving ax_routes]
end

let route_name = function
  | Pages.Home _ -> "home"
  | Pages.User _ -> "user"
  | Pages.Create _ -> "create"
;;

let show_entry (m, p, r) =
  Printf.sprintf "%s %s -> %s" (Ax_types.Method.to_string m) p (route_name r)
;;

let show_lookup = function
  | Ax_ui.Matched (route, params) ->
    Printf.sprintf
      "Matched[%s id=%s]"
      (route_name route)
      (match Ax_router.Params.get params "id" with
       | Some s -> s
       | None -> "-")
  | Ax_ui.No_route -> "No_route"
  | Ax_ui.Method_not_allowed _ -> "Method_not_allowed"
;;

let%expect_test "ax_routes to_entry and route_label" =
  print_endline (show_entry (Pages.to_entry (Pages.User ("GET", "/users/:id"))));
  (match Pages.route_label (Pages.User ("GET", "/users/:id")) with
   | Ok s -> print_endline ("label=" ^ s)
   | Error e -> print_endline ("label_err=" ^ e));
  (match Pages.route_label (Pages.Home ("GET", "no-slash")) with
   | Ok s -> print_endline ("bad=" ^ s)
   | Error e -> print_endline ("bad_err=" ^ e));
  [%expect
    {|
    GET /users/:id -> user
    label=GET /users/:id
    bad_err=pattern must start with '/'
    |}]
;;

let%expect_test "ax_routes feeds Ax_ui.routes table" =
  let tbl =
    match
      Ax_ui.routes
        (List.map
           Pages.to_entry
           [ Pages.Home ("GET", "/")
           ; Pages.User ("GET", "/users/:id")
           ; Pages.Create ("POST", "/users")
           ])
    with
    | Ok t -> t
    | Error e -> failwith e
  in
  print_endline (show_lookup (Ax_ui.route_lookup tbl Ax_types.Method.Get "/users/42"));
  print_endline (show_lookup (Ax_ui.route_lookup tbl Ax_types.Method.Post "/users"));
  print_endline (show_lookup (Ax_ui.route_lookup tbl Ax_types.Method.Get "/nope"));
  [%expect
    {|
    Matched[user id=42]
    Matched[create id=-]
    No_route
    |}]
;;

module type Routes_sig = sig
  type route =
    | Home of string * string
    | User of string * string
  [@@deriving ax_routes]
end

module Routes_impl : Routes_sig = struct
  type route =
    | Home of string * string
    | User of string * string
  [@@deriving ax_routes]
end

let%expect_test "ax_routes signature context emits helpers" =
  let entry = Routes_impl.to_entry (Routes_impl.User ("GET", "/u/:id")) in
  let m, p, _ = entry in
  print_endline (Printf.sprintf "%s %s" (Ax_types.Method.to_string m) p);
  [%expect {| GET /u/:id |}]
;;

let%expect_test "ax.el element with attributes" =
  let node = [%ax.el "h1" [ Ax_ui.text "Title" ] [ "class", "title"; "id", "main" ]] in
  print_endline (Ax_ui.render node);
  [%expect {| <h1 class="title" id="main">Title</h1> |}]
;;

let%expect_test "ax.el nested children and empty attrs" =
  let node =
    [%ax.el "div" [ [%ax.el "span" [ Ax_ui.text "inner" ] []]; Ax_ui.text "tail" ] []]
  in
  print_endline (Ax_ui.render node);
  [%expect {| <div><span>inner</span>tail</div> |}]
;;

let%expect_test "ax.text wraps string as text node" =
  let node = [%ax.text "plain <b>not markup</b>"] in
  print_endline (Ax_ui.render node);
  [%expect {| plain &lt;b&gt;not markup&lt;/b&gt; |}]
;;

let%expect_test "ax.text accepts computed string" =
  let who = "world" in
  let node = [%ax.text "hello " ^ who] in
  print_endline (Ax_ui.render node);
  [%expect {| hello world |}]
;;

let%expect_test "ax.attr adds attribute to element" =
  let node = [%ax.attr "class" "btn" [%ax.el "button" [ Ax_ui.text "Hi" ] []]] in
  print_endline (Ax_ui.render node);
  [%expect {| <button class="btn">Hi</button> |}]
;;

let%expect_test "ax.attr chains attributes" =
  let node =
    [%ax.attr
      "id" "main" [%ax.attr "class" "card" [%ax.el "div" [ Ax_ui.text "body" ] []]]]
  in
  print_endline (Ax_ui.render node);
  [%expect {| <div class="card" id="main">body</div> |}]
;;

let%expect_test "ax.html element with attributes" =
  let node = [%html {|<h1 class="title" id="main">Title</h1>|}] in
  print_endline (Ax_ui.render node);
  [%expect {| <h1 class="title" id="main">Title</h1> |}]
;;

let%expect_test "ax.html nested elements and text" =
  let node = [%html {|<div class="card"><span>inner</span>tail</div>|}] in
  print_endline (Ax_ui.render node);
  [%expect {| <div class="card"><span>inner</span>tail</div> |}]
;;

let%expect_test "ax.html decodes entities in text" =
  let node = [%html {|<p>Fish &amp; Chips &lt;ok&gt; &#39;hi&#39;</p>|}] in
  print_endline (Ax_ui.render node);
  [%expect {| <p>Fish &amp; Chips &lt;ok&gt; 'hi'</p> |}]
;;

let%expect_test "ax.html single-quoted attrs and self-closing" =
  let node = [%html {|<div data-x='1'><hr/></div>|}] in
  print_endline (Ax_ui.render node);
  [%expect {| <div data-x="1"><hr></hr></div> |}]
;;

let%expect_test "ax.html text-only payload" =
  let node = [%html {|hello &lt;world&gt;|}] in
  print_endline (Ax_ui.render node);
  [%expect {| hello &lt;world&gt; |}]
;;

let%expect_test "ax.styled attaches class payload" =
  let node =
    [%ax.styled (Ax_style.class_ "btn") [%ax.el "button" [ Ax_ui.text "Hi" ] []]]
  in
  print_endline (Ax_ui.render node);
  [%expect {| <button class="btn">Hi</button> |}]
;;

let%expect_test "ax.styled attaches inline style declarations" =
  let node =
    [%ax.styled
      (Ax_style.style [ "color", "red"; "margin", "0" ]) [%html {|<div>x</div>|}]]
  in
  print_endline (Ax_ui.render node);
  [%expect {| <div style="color: red; margin: 0">x</div> |}]
;;
