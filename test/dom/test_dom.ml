let%expect_test "ax_dom create and mount render deterministically" =
  let doc = Ax_dom.create () in
  Printf.printf
    "empty=%s\n"
    (match Ax_dom.mounted_html "#app" doc with
     | Some _ -> "some"
     | None -> "none");
  let doc =
    doc
    |> Ax_dom.mount "#app" (Ax_html.el "h1" [ Ax_html.text "hello" ])
    |> Ax_dom.mount
         "#nav"
         (Ax_html.el "a" [ Ax_html.text "home" ] |> Ax_html.attr "href" "/")
  in
  (match Ax_dom.mounted_html "#app" doc with
   | Some h -> print_endline h
   | None -> print_endline "missing");
  (match Ax_dom.mounted_html "#nav" doc with
   | Some h -> print_endline h
   | None -> print_endline "missing");
  [%expect
    {|
    empty=none
    <h1>hello</h1>
    <a href="/">home</a>
    |}]
;;

let%expect_test "ax_dom remount replaces target" =
  let doc =
    Ax_dom.create ()
    |> Ax_dom.mount "#app" (Ax_html.el "p" [ Ax_html.text "v1" ])
    |> Ax_dom.mount "#app" (Ax_html.el "p" [ Ax_html.text "v2 & <esc>" ])
  in
  (match Ax_dom.mounted_html "#app" doc with
   | Some h -> print_endline h
   | None -> print_endline "missing");
  [%expect {|<p>v2 &amp; &lt;esc&gt;</p>|}]
;;

let%expect_test "ax_dom unmount and mounts ordering" =
  let el t = Ax_html.el "p" [ Ax_html.text t ] in
  let doc =
    Ax_dom.create ()
    |> Ax_dom.mount "#a" (el "a1")
    |> Ax_dom.mount "#b" (el "b1")
    |> Ax_dom.mount "#a" (el "a2")
  in
  Printf.printf "order=%s\n" (String.concat "," (List.map fst (Ax_dom.mounts doc)));
  let doc = Ax_dom.unmount "#missing" doc in
  Printf.printf "noop=%d\n" (List.length (Ax_dom.mounts doc));
  let doc = Ax_dom.unmount "#a" doc in
  Printf.printf
    "after=%s a=%s\n"
    (String.concat "," (List.map fst (Ax_dom.mounts doc)))
    (match Ax_dom.mounted_html "#a" doc with
     | Some _ -> "some"
     | None -> "none");
  let doc = Ax_dom.mount "#a" (el "a3") doc in
  Printf.printf
    "remount=%s\n"
    (match Ax_dom.mounted_html "#a" doc with
     | Some h -> h
     | None -> "missing");
  [%expect
    {|
    order=#a,#b
    noop=2
    after=#b a=none
    remount=<p>a3</p>
    |}]
;;

let%expect_test "ax_dom update transforms mounted node, no-op when absent" =
  let doc =
    Ax_dom.create ()
    |> Ax_dom.mount "#app" (Ax_html.el "p" [ Ax_html.text "v1" ])
    |> Ax_dom.mount "#nav" (Ax_html.el "a" [ Ax_html.text "home" ])
  in
  let bump = Ax_html.set_attr "data-v" "2" in
  let doc = Ax_dom.update "#app" bump doc in
  (match Ax_dom.mounted_html "#app" doc with
   | Some h -> print_endline h
   | None -> print_endline "missing");
  (match Ax_dom.mounted_html "#nav" doc with
   | Some h -> print_endline h
   | None -> print_endline "missing");
  let before = Ax_dom.mounts doc in
  let doc = Ax_dom.update "#missing" bump doc in
  Printf.printf "noop=%b\n" (Ax_dom.mounts doc = before);
  [%expect
    {|
      <p data-v="2">v1</p>
      <a>home</a>
      noop=true
    |}]
;;

let%expect_test "ax_dom mounted returns node option across states" =
  let doc =
    Ax_dom.create () |> Ax_dom.mount "#app" (Ax_html.el "p" [ Ax_html.text "v1" ])
  in
  let show label doc target =
    Printf.printf
      "%s=%s\n"
      label
      (match Ax_dom.mounted target doc with
       | Some n -> Ax_html.render n
       | None -> "none")
  in
  show "present" doc "#app";
  show "missing" doc "#nope";
  let doc = Ax_dom.unmount "#app" doc in
  show "unmounted" doc "#app";
  let doc = Ax_dom.mount "#app" (Ax_html.el "p" [ Ax_html.text "v2" ]) doc in
  show "remounted" doc "#app";
  [%expect
    {|
      present=<p>v1</p>
      missing=none
      unmounted=none
      remounted=<p>v2</p>
    |}]
;;
