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
