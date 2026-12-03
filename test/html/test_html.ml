let%expect_test "ax_html render escapes text and attributes" =
  let tree =
    Ax_html.el
      "div"
      [ Ax_html.el "a" [ Ax_html.text "x&y" ] |> Ax_html.attr "title" "say \"hi\" <'>'" ]
  in
  print_endline (Ax_html.render tree);
  [%expect {| <div><a title="say &quot;hi&quot; &lt;&#39;&gt;&#39;">x&amp;y</a></div> |}]
;;

let%expect_test "ax_html to_response wraps rendered node" =
  let node = Ax_html.el "p" [ Ax_html.text "hi" ] in
  let r = Ax_html.to_response node in
  let r404 = Ax_html.to_response ~status:Ax_types.Status.not_found node in
  Printf.printf
    "ok status=%d len=%d\n"
    (Ax_types.Response.status_code r)
    (Ax_types.Body.length (Ax_types.Response.body r));
  Printf.printf "nf status=%d\n" (Ax_types.Response.status_code r404);
  [%expect
    {|
    ok status=200 len=9
    nf status=404
    |}]
;;
