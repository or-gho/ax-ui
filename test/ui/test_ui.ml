let%expect_test "render nested element tree" =
  let tree =
    Ax_ui.el "div" [ Ax_ui.el "p" [ Ax_ui.text "hello & <world>" ]; Ax_ui.text "tail" ]
  in
  print_endline (Ax_ui.render tree);
  [%expect
    {|
<div><p>hello &amp; &lt;world&gt;</p>tail</div>
|}]
;;

let%expect_test "render element with attributes" =
  let tree =
    Ax_ui.el "a" [ Ax_ui.text "x" ]
    |> Ax_ui.attr "href" "/p?a=1&b=2"
    |> Ax_ui.attr "title" "say \"hi\" <&'>"
  in
  print_endline (Ax_ui.render tree);
  [%expect
    {|
<a href="/p?a=1&amp;b=2" title="say &quot;hi&quot; &lt;&amp;&#39;&gt;">x</a>
|}]
;;

let%expect_test "contract violations raise assert" =
  let outcome f =
    try
      ignore (f ());
      "no assert"
    with
    | Assert_failure _ -> "assert"
  in
  print_endline (outcome (fun () -> Ax_ui.el "" []));
  print_endline (outcome (fun () -> Ax_ui.attr "" "v" (Ax_ui.el "a" [])));
  print_endline (outcome (fun () -> Ax_ui.attr "k" "v" (Ax_ui.text "t")));
  [%expect
    {|
assert
assert
assert
|}]
;;

let%expect_test "qcheck: rendered text has no raw specials" =
  let specials = [| '&'; '<'; '>'; '"'; '\''; 'a'; ' '; '0' |] in
  let gen_char =
    QCheck.Gen.oneof
      [ QCheck.Gen.char
      ; QCheck.Gen.int_bound (Array.length specials - 1)
        |> QCheck.Gen.map (fun i -> specials.(i))
      ]
  in
  let gen_string = QCheck.string_size_of (QCheck.Gen.int_bound 40) gen_char in
  let well_formed out =
    let len = String.length out in
    let rec go i =
      i >= len
      ||
      match out.[i] with
      | '<' | '>' -> false
      | '&' ->
        let rest = String.sub out i (min 6 (len - i)) in
        (String.starts_with ~prefix:"&amp;" rest
         || String.starts_with ~prefix:"&lt;" rest
         || String.starts_with ~prefix:"&gt;" rest)
        && go (i + 1)
      | _ -> go (i + 1)
    in
    go 0
  in
  let test =
    QCheck.Test.make ~name:"render_text_escaping" gen_string (fun s ->
      well_formed (Ax_ui.render (Ax_ui.text s)))
  in
  QCheck.Test.check_exn test;
  print_endline "qcheck ok";
  [%expect
    {|
qcheck ok
|}]
;;

let%expect_test "children and map on nested tree" =
  let tree =
    Ax_ui.el "div" [ Ax_ui.el "p" [ Ax_ui.text "a" ]; Ax_ui.el "span" [ Ax_ui.text "b" ] ]
  in
  Printf.printf "child_count=%d\n" (List.length (Ax_ui.children tree));
  Printf.printf "text_children=%d\n" (List.length (Ax_ui.children (Ax_ui.text "x")));
  let mapped = Ax_ui.map (fun c -> Ax_ui.attr "data-n" "1" c) tree in
  print_endline (Ax_ui.render mapped);
  [%expect
    {|
child_count=2
text_children=0
<div><p data-n="1">a</p><span data-n="1">b</span></div>
|}]
;;

let%expect_test "map leaves text node unchanged" =
  let t = Ax_ui.text "solo" in
  print_endline (Ax_ui.render (Ax_ui.map (fun _ -> Ax_ui.text "other") t));
  [%expect
    {|
solo
|}]
;;

let%expect_test "tag and is_el on text and element" =
  let show name n =
    Printf.printf
      "%s: tag=%s is_el=%b\n"
      name
      (match Ax_ui.tag n with
       | Some t -> "Some " ^ t
       | None -> "None")
      (Ax_ui.is_el n)
  in
  show "text" (Ax_ui.text "x");
  show "el" (Ax_ui.el "div" []);
  show "el_attr" (Ax_ui.el "span" [] |> Ax_ui.attr "class" "c");
  [%expect
    {|
text: tag=None is_el=false
el: tag=Some div is_el=true
el_attr: tag=Some span is_el=true
|}]
;;

let%expect_test "is_el usable inside map for conditional transform" =
  let tree = Ax_ui.el "ul" [ Ax_ui.el "li" [ Ax_ui.text "a" ]; Ax_ui.text "orphan" ] in
  let mark_els =
    Ax_ui.map (fun c -> if Ax_ui.is_el c then Ax_ui.attr "data-item" "" c else c) tree
  in
  print_endline (Ax_ui.render mark_els);
  [%expect
    {|
<ul><li data-item="">a</li>orphan</ul>
|}]
;;

let%expect_test "iter visits nodes in pre-order" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el "section" [ Ax_ui.el "span" [ Ax_ui.text "b" ]; Ax_ui.text "c" ]
      ]
  in
  Ax_ui.iter
    (fun n ->
       match Ax_ui.tag n with
       | Some t -> Printf.printf "el %s\n" t
       | None -> print_endline "text")
    tree;
  [%expect
    {|
el div
el p
text
el section
el span
text
text
|}]
;;

let%expect_test "fold accumulates over pre-order nodes" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el "section" [ Ax_ui.el "span" [ Ax_ui.text "b" ]; Ax_ui.text "c" ]
      ]
  in
  let els, texts =
    Ax_ui.fold (fun (e, t) n -> if Ax_ui.is_el n then e + 1, t else e, t + 1) (0, 0) tree
  in
  Printf.printf "els=%d texts=%d\n" els texts;
  [%expect
    {|
els=4 texts=3
|}]
;;

let%expect_test "exists reports match and non-match" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el "section" [ Ax_ui.el "span" [ Ax_ui.text "b" ] ]
      ]
  in
  let has_tag t n = Ax_ui.tag n = Some t in
  Printf.printf
    "span=%b table=%b leaf=%b miss=%b\n"
    (Ax_ui.exists (has_tag "span") tree)
    (Ax_ui.exists (has_tag "table") tree)
    (Ax_ui.exists (fun n -> Ax_ui.render n = "b") tree)
    (Ax_ui.exists (fun n -> Ax_ui.render n = "zzz") tree);
  [%expect
    {|
span=true table=false leaf=true miss=false
|}]
;;

let%expect_test "find returns first match in pre-order" =
  let tree =
    Ax_ui.el
      "ul"
      [ Ax_ui.el "li" [ Ax_ui.text "x" ] |> Ax_ui.attr "id" "first"
      ; Ax_ui.el "li" [ Ax_ui.text "y" ] |> Ax_ui.attr "id" "second"
      ; Ax_ui.el "li" [ Ax_ui.text "z" ] |> Ax_ui.attr "id" "third"
      ]
  in
  let is_li n = Ax_ui.tag n = Some "li" in
  (match Ax_ui.find is_li tree with
   | Some n -> print_endline (Ax_ui.render n)
   | None -> print_endline "none");
  (match Ax_ui.find (fun n -> Ax_ui.tag n = Some "table") tree with
   | Some n -> print_endline (Ax_ui.render n)
   | None -> print_endline "none");
  [%expect
    {|
<li id="first">x</li>
none
|}]
;;

let%expect_test "attrs reads back attribute list in order" =
  let show name n =
    Printf.printf
      "%s: [%s]\n"
      name
      (String.concat ", " (List.map (fun (k, v) -> k ^ "=" ^ v) (Ax_ui.attrs n)))
  in
  show "text" (Ax_ui.text "x");
  show "el_plain" (Ax_ui.el "div" []);
  show "el_attred" (Ax_ui.el "a" [] |> Ax_ui.attr "href" "/p" |> Ax_ui.attr "title" "t");
  [%expect
    {|
text: []
el_plain: []
el_attred: [href=/p, title=t]
|}]
;;

let%expect_test "route_label validates pattern and formats method" =
  print_endline
    (match Ax_ui.route_label Ax_types.Method.Get "/users/:id" with
     | Ok s -> s
     | Error e -> "ERR " ^ e);
  print_endline
    (match Ax_ui.route_label Ax_types.Method.Post "/a/*/b" with
     | Ok s -> s
     | Error e -> "ERR " ^ e);
  print_endline
    (match Ax_ui.route_label (Ax_types.Method.Custom "PURGE") "no-slash" with
     | Ok s -> s
     | Error e -> "ERR " ^ e);
  [%expect
    {|
GET /users/:id
ERR `*` wildcard must be the last segment
ERR pattern must start with '/'
|}]
;;
