let%expect_test "ax_style class and style payloads" =
  let cls = Ax_style.classes [ "card"; "wide" ] in
  let sty = Ax_style.style [ "color", "red"; "margin", "0 auto" ] in
  Printf.printf "cls=%s/%s\n" (Ax_style.attr_name cls) (Ax_style.value cls);
  Printf.printf "sty=%s/%s\n" (Ax_style.attr_name sty) (Ax_style.value sty);
  [%expect
    {|
cls=class/card wide
sty=style/color: red; margin: 0 auto
|}]
;;

let%expect_test "ax_style single class" =
  let c = Ax_style.class_ "btn" in
  Printf.printf "%s=%s\n" (Ax_style.attr_name c) (Ax_style.value c);
  [%expect {|class=btn|}]
;;
