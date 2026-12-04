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

let%expect_test "ax_style hash_class is deterministic and valid" =
  let s = Ax_style.style [ "color", "red"; "margin", "0 auto" ] in
  let h1 = Ax_style.hash_class s in
  let h2 = Ax_style.hash_class s in
  let other = Ax_style.style [ "color", "blue" ] in
  Printf.printf
    "h=%s stable=%b distinct=%b\n"
    h1
    (h1 = h2)
    (h1 <> Ax_style.hash_class other);
  [%expect {| h=ax-5b1aea29 stable=true distinct=true |}]
;;

let%expect_test "ax_style hash_class covers classes payload" =
  let c = Ax_style.class_ "btn" in
  let multi = Ax_style.classes [ "card"; "wide" ] in
  Printf.printf "single=%s multi=%s\n" (Ax_style.hash_class c) (Ax_style.hash_class multi);
  [%expect {| single=ax-38933139 multi=ax-ebc13b5b |}]
;;

let%expect_test "ax_style stylesheet dedups and emits css" =
  let s1 = Ax_style.style [ "color", "red" ] in
  let s2 = Ax_style.style [ "display", "flex" ] in
  let css = Ax_style.stylesheet [ s1; s2; s1 ] in
  print_endline css;
  [%expect
    {|
.ax-ff64b768 { color: red; }
.ax-29823a2e { display: flex; }
|}]
;;

let%expect_test "ax_style combine classes and style yields Both attrs" =
  let both =
    Ax_style.combine
      (Ax_style.classes [ "card"; "wide" ])
      (Ax_style.style [ "color", "red"; "margin", "0 auto" ])
  in
  List.iter (fun (k, v) -> Printf.printf "%s=%s\n" k v) (Ax_style.attrs both);
  Printf.printf "first=%s/%s\n" (Ax_style.attr_name both) (Ax_style.value both);
  [%expect
    {|
    class=card wide
    style=color: red; margin: 0 auto
    first=class/card wide
    |}]
;;

let%expect_test "ax_style combine dedups classes and orders decls" =
  let a = Ax_style.classes [ "card"; "wide" ] in
  let b = Ax_style.combine a (Ax_style.classes [ "wide"; "dark" ]) in
  let c = Ax_style.combine (Ax_style.style [ "color", "red" ]) b in
  List.iter (fun (k, v) -> Printf.printf "%s=%s\n" k v) (Ax_style.attrs c);
  [%expect
    {|
    class=card wide dark
    style=color: red
    |}]
;;

let%expect_test "ax_style combine same-kind stays single attr" =
  let cc = Ax_style.combine (Ax_style.class_ "a") (Ax_style.class_ "b") in
  let ss =
    Ax_style.combine
      (Ax_style.style [ "color", "red" ])
      (Ax_style.style [ "display", "flex" ])
  in
  Printf.printf "cc=%s/%s\n" (Ax_style.attr_name cc) (Ax_style.value cc);
  Printf.printf "ss=%s/%s\n" (Ax_style.attr_name ss) (Ax_style.value ss);
  [%expect
    {|
    cc=class/a b
    ss=style/color: red; display: flex
    |}]
;;

let%expect_test "ax_style add_class and add_decl incrementally" =
  let t = Ax_style.class_ "card" in
  let t = Ax_style.add_class "wide" t in
  let t = Ax_style.add_class "wide" t in
  let t = Ax_style.add_decl "color" "red" t in
  let t = Ax_style.add_decl "margin" "0" t in
  List.iter (fun (k, v) -> Printf.printf "%s=%s\n" k v) (Ax_style.attrs t);
  [%expect
    {|
    class=card wide
    style=color: red; margin: 0
    |}]
;;

let%expect_test "ax_style stylesheet emits rules for Both decls" =
  let both =
    Ax_style.combine (Ax_style.class_ "card") (Ax_style.style [ "color", "red" ])
  in
  let cls = Ax_style.class_ "plain" in
  let css = Ax_style.stylesheet [ cls; both ] in
  print_endline css;
  [%expect {| .ax-04d63ae5 { color: red; } |}]
;;
