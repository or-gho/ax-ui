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
