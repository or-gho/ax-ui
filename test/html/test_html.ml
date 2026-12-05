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

let%expect_test "ax_html to_buffer appends and matches render" =
  let plain = Ax_html.el "p" [ Ax_html.text "hello" ] in
  let escaped =
    Ax_html.el "a" [ Ax_html.text "x<&>y" ] |> Ax_html.attr "title" "a\"b'c"
  in
  let buf = Buffer.create 16 in
  Buffer.add_string buf "PRE:";
  Ax_html.to_buffer buf plain;
  Ax_html.to_buffer buf escaped;
  Printf.printf "buf=%S\n" (Buffer.contents buf);
  Printf.printf
    "eq=%b\n"
    (Buffer.contents buf = "PRE:" ^ Ax_html.render plain ^ Ax_html.render escaped);
  [%expect
    {|
buf="PRE:<p>hello</p><a title=\"a&quot;b&#39;c\">x&lt;&amp;&gt;y</a>"
eq=true
|}]
;;

let%expect_test "ax_html set_attr replaces and appends" =
  let node =
    Ax_html.el "div" []
    |> Ax_html.attr "id" "a"
    |> Ax_html.attr "class" "x"
    |> Ax_html.set_attr "id" "b"
    |> Ax_html.set_attr "title" "t"
  in
  print_endline (Ax_html.render node);
  [%expect {| <div class="x" id="b" title="t"></div> |}]
;;

let%expect_test "ax_html set_attr dedups repeated attr names" =
  let node =
    Ax_html.el "div" []
    |> Ax_html.attr "class" "a"
    |> Ax_html.attr "id" "i"
    |> Ax_html.attr "class" "b"
    |> Ax_html.set_attr "class" "c"
  in
  print_endline (Ax_html.render node);
  [%expect {| <div id="i" class="c"></div> |}]
;;

let%expect_test "ax_html remove_attr drops names and keeps order" =
  let node =
    Ax_html.el "div" []
    |> Ax_html.attr "id" "i"
    |> Ax_html.attr "class" "c"
    |> Ax_html.attr "title" "t"
    |> Ax_html.remove_attr "class"
    |> Ax_html.remove_attr "absent"
  in
  print_endline (Ax_html.render node);
  [%expect {| <div id="i" title="t"></div> |}]
;;

let%expect_test "ax_html void elements emit no close tag" =
  let input =
    Ax_html.el "input" [] |> Ax_html.attr "type" "text" |> Ax_html.attr "name" "email"
  in
  let br = Ax_html.el "br" [] in
  let img =
    Ax_html.el "img" [] |> Ax_html.attr "src" "a.png" |> Ax_html.attr "alt" "a&b"
  in
  let meta = Ax_html.el "meta" [] |> Ax_html.attr "charset" "utf-8" in
  print_endline (Ax_html.render input);
  print_endline (Ax_html.render br);
  print_endline (Ax_html.render img);
  print_endline (Ax_html.render meta);
  let mixed = Ax_html.el "div" [ input; br; Ax_html.el "span" [ Ax_html.text "x" ] ] in
  print_endline (Ax_html.render mixed);
  [%expect
    {|
    <input type="text" name="email">
    <br>
    <img src="a.png" alt="a&amp;b">
    <meta charset="utf-8">
    <div><input type="text" name="email"><br><span>x</span></div>
    |}]
;;

let%expect_test "ax_html void element with children raises" =
  let bad = Ax_html.el "input" [ Ax_html.text "oops" ] in
  print_endline
    (string_of_bool
       (try
          ignore (Ax_html.render bad);
          false
        with
        | Assert_failure _ -> true));
  [%expect {| true |}]
;;

let%expect_test "ax_html void check is case-insensitive" =
  let upper = Ax_html.el "BR" [] in
  print_endline (Ax_html.render upper);
  [%expect {| <BR> |}]
;;
