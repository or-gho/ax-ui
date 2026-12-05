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

let%expect_test "set_children replaces children, preserves tag and attrs" =
  let node =
    Ax_ui.el "div" [ Ax_ui.el "p" [ Ax_ui.text "old" ] ]
    |> Ax_ui.attr "id" "root"
    |> Ax_ui.attr "class" "box"
  in
  let updated =
    Ax_ui.set_children [ Ax_ui.el "span" [ Ax_ui.text "new1" ]; Ax_ui.text "tail" ] node
  in
  print_endline (Ax_ui.render updated);
  Printf.printf "kids=%d\n" (List.length (Ax_ui.children updated));
  print_endline (Ax_ui.render (Ax_ui.set_children [] (Ax_ui.text "t")));
  [%expect
    {|
    <div id="root" class="box"><span>new1</span>tail</div>
    kids=2
    t
    |}]
;;

let%expect_test "map_children transforms whole child list" =
  let node =
    Ax_ui.el
      "ul"
      [ Ax_ui.el "li" [ Ax_ui.text "a" ]
      ; Ax_ui.el "li" [ Ax_ui.text "b" ]
      ; Ax_ui.el "li" [ Ax_ui.text "c" ]
      ]
    |> Ax_ui.attr "id" "list"
  in
  let reversed = Ax_ui.map_children List.rev node in
  print_endline (Ax_ui.render reversed);
  let kept = Ax_ui.map_children (List.filter (fun c -> Ax_ui.inner_text c <> "b")) node in
  print_endline (Ax_ui.render kept);
  print_endline
    (Ax_ui.render (Ax_ui.map_children (fun _ -> assert false) (Ax_ui.text "x")));
  [%expect
    {|
    <ul id="list"><li>c</li><li>b</li><li>a</li></ul>
    <ul id="list"><li>a</li><li>c</li></ul>
    x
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

let%expect_test "leaves collects childless nodes in pre-order" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el "span" []
      ; Ax_ui.el "section" [ Ax_ui.el "b" [ Ax_ui.text "x" ]; Ax_ui.text "y" ]
      ]
  in
  let show n =
    match Ax_ui.tag n with
    | Some t -> Printf.printf "el:%s" t
    | None -> Printf.printf "text:%s" (Ax_ui.inner_text n)
  in
  List.iter
    (fun n ->
       show n;
       print_string " ")
    (Ax_ui.leaves tree);
  print_newline ();
  List.iter
    (fun n ->
       show n;
       print_string " ")
    (Ax_ui.leaves (Ax_ui.text "solo"));
  print_newline ();
  List.iter
    (fun n ->
       show n;
       print_string " ")
    (Ax_ui.leaves (Ax_ui.el "hr" []));
  print_newline ();
  [%expect
    {|
    text:a el:span text:x text:y
    text:solo
    el:hr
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

let%expect_test "text_of returns payload for Text, None for El" =
  let show name n =
    Printf.printf
      "%s: text_of=%s\n"
      name
      (match Ax_ui.text_of n with
       | Some s -> "Some " ^ s
       | None -> "None")
  in
  show "text" (Ax_ui.text "hello");
  show "el" (Ax_ui.el "div" [ Ax_ui.text "inner" ]);
  [%expect
    {|
    text: text_of=Some hello
    el: text_of=None
    |}]
;;

let%expect_test "inner_text concatenates text payloads in document order" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "hello" ]
      ; Ax_ui.text " "
      ; Ax_ui.el "span" [ Ax_ui.text "wor"; Ax_ui.text "ld" ]
      ; Ax_ui.el "br" []
      ]
  in
  Printf.printf "tree=[%s]\n" (Ax_ui.inner_text tree);
  Printf.printf "bare=[%s]\n" (Ax_ui.inner_text (Ax_ui.text "solo"));
  Printf.printf "empty=[%s]\n" (Ax_ui.inner_text (Ax_ui.el "div" []));
  [%expect
    {|
    tree=[hello world]
    bare=[solo]
    empty=[]
    |}]
;;

let%expect_test "inner_html renders children markup without wrapper" =
  let tree =
    Ax_ui.el "div" [ Ax_ui.el "p" [ Ax_ui.text "a<&>" ]; Ax_ui.text "tail" ]
    |> Ax_ui.attr "id" "x"
  in
  Printf.printf "el=[%s]\n" (Ax_ui.inner_html tree);
  Printf.printf "full=[%s]\n" (Ax_ui.render tree);
  Printf.printf "text=[%s]\n" (Ax_ui.inner_html (Ax_ui.text "x<y"));
  Printf.printf "empty=[%s]\n" (Ax_ui.inner_html (Ax_ui.el "br" []));
  [%expect
    {|
    el=[<p>a&lt;&amp;&gt;</p>tail]
    full=[<div id="x"><p>a&lt;&amp;&gt;</p>tail</div>]
    text=[x&lt;y]
    empty=[]
    |}]
;;

let%expect_test "depth measures longest root-to-leaf path in nodes" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el
          "section"
          [ Ax_ui.el "span" [ Ax_ui.text "b" ]
          ; Ax_ui.el "span" [ Ax_ui.el "b" [ Ax_ui.text "deep" ] ]
          ]
      ]
  in
  Printf.printf "tree=%d\n" (Ax_ui.depth tree);
  Printf.printf "flat=%d\n" (Ax_ui.depth (Ax_ui.el "div" [ Ax_ui.el "br" [] ]));
  Printf.printf
    "text=%d empty=%d\n"
    (Ax_ui.depth (Ax_ui.text "x"))
    (Ax_ui.depth (Ax_ui.el "br" []));
  [%expect
    {|
    tree=5
    flat=2
    text=1 empty=1
    |}]
;;

let%expect_test "size counts every node in the tree" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el
          "section"
          [ Ax_ui.el "span" [ Ax_ui.text "b" ]
          ; Ax_ui.el "span" [ Ax_ui.el "b" [ Ax_ui.text "deep" ] ]
          ]
      ]
  in
  Printf.printf "tree=%d\n" (Ax_ui.size tree);
  Printf.printf "flat=%d\n" (Ax_ui.size (Ax_ui.el "div" [ Ax_ui.el "br" [] ]));
  Printf.printf
    "text=%d empty=%d\n"
    (Ax_ui.size (Ax_ui.text "x"))
    (Ax_ui.size (Ax_ui.el "br" []));
  [%expect
    {|
    tree=9
    flat=2
    text=1 empty=1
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

let%expect_test "find_all returns all matches in pre-order" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el
          "section"
          [ Ax_ui.el "span" [ Ax_ui.text "b" ]; Ax_ui.el "span" [ Ax_ui.text "c" ] ]
      ; Ax_ui.el "p" [ Ax_ui.text "d" ]
      ]
  in
  let show tag =
    let matches = Ax_ui.find_all (fun n -> Ax_ui.tag n = Some tag) tree in
    Printf.printf "%s=%d:" tag (List.length matches);
    List.iter (fun n -> Printf.printf " %s" (Ax_ui.render n)) matches;
    print_newline ()
  in
  show "p";
  show "span";
  show "table";
  let container_or_leaf n =
    match Ax_ui.tag n with
    | Some "section" | Some "span" -> true
    | _ -> false
  in
  let nested = Ax_ui.find_all container_or_leaf tree in
  Printf.printf "nested=%d:" (List.length nested);
  List.iter (fun n -> Printf.printf " %s" (Ax_ui.render n)) nested;
  print_newline ();
  [%expect
    {|
    p=2: <p>a</p> <p>d</p>
    span=2: <span>b</span> <span>c</span>
    table=0:
    nested=3: <section><span>b</span><span>c</span></section> <span>b</span> <span>c</span>
    |}]
;;

let%expect_test "count tallies nodes satisfying a predicate" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el
          "section"
          [ Ax_ui.el "span" [ Ax_ui.text "b" ]; Ax_ui.el "span" [ Ax_ui.text "c" ] ]
      ; Ax_ui.el "p" [ Ax_ui.text "d" ]
      ]
  in
  let has_tag tag n = Ax_ui.tag n = Some tag in
  Printf.printf
    "p=%d span=%d table=%d\n"
    (Ax_ui.count (has_tag "p") tree)
    (Ax_ui.count (has_tag "span") tree)
    (Ax_ui.count (has_tag "table") tree);
  Printf.printf
    "text=%d el=%d any=%d\n"
    (Ax_ui.count (fun n -> Ax_ui.text_of n <> None) tree)
    (Ax_ui.count Ax_ui.is_el tree)
    (Ax_ui.count (fun _ -> true) tree);
  Printf.printf "lone=%d\n" (Ax_ui.count (fun _ -> true) (Ax_ui.text "x"));
  [%expect
    {|
    p=2 span=2 table=0
    text=4 el=6 any=10
    lone=1
    |}]
;;

let%expect_test "find_map returns the first mapped value in pre-order" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el
          "section"
          [ Ax_ui.el "span" [ Ax_ui.text "b" ]; Ax_ui.el "span" [ Ax_ui.text "c" ] ]
      ; Ax_ui.el "p" [ Ax_ui.text "d" ]
      ]
  in
  let show label v =
    Printf.printf
      "%s=%s\n"
      label
      (match v with
       | Some s -> s
       | None -> "-")
  in
  show
    "first_p_or_span"
    (Ax_ui.find_map
       (fun n ->
          match Ax_ui.tag n with
          | Some t when t = "p" || t = "span" -> Some t
          | _ -> None)
       tree);
  show "first_text" (Ax_ui.find_map Ax_ui.text_of tree);
  show "first_el_text" (Ax_ui.find_map (fun n -> Some (Ax_ui.render n)) tree);
  show "none" (Ax_ui.find_map (fun _ -> None) tree);
  show "lone" (Ax_ui.find_map Ax_ui.text_of (Ax_ui.text "x"));
  [%expect
    {|
    first_p_or_span=p
    first_text=a
    first_el_text=<div><p>a</p><section><span>b</span><span>c</span></section><p>d</p></div>
    none=-
    lone=x
    |}]
;;

let%expect_test "map_deep transforms every element bottom-up" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el "section" [ Ax_ui.el "span" [ Ax_ui.text "b" ] ]
      ]
    |> Ax_ui.attr "id" "root"
  in
  let mark n = if Ax_ui.is_el n then Ax_ui.attr "data-m" "1" n else n in
  print_endline (Ax_ui.render (Ax_ui.map_deep mark tree));
  [%expect
    {| <div id="root" data-m="1"><p data-m="1">a</p><section data-m="1"><span data-m="1">b</span></section></div> |}]
;;

let%expect_test "mapi_deep assigns pre-order indices bottom-up" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el
          "section"
          [ Ax_ui.el "span" [ Ax_ui.text "b" ]; Ax_ui.el "span" [ Ax_ui.text "c" ] ]
      ]
  in
  let mark idx n =
    if Ax_ui.is_el n then Ax_ui.attr "data-i" (string_of_int idx) n else n
  in
  print_endline (Ax_ui.render (Ax_ui.mapi_deep mark tree));
  [%expect
    {| <div data-i="0"><p data-i="1">a</p><section data-i="3"><span data-i="4">b</span><span data-i="6">c</span></section></div> |}]
;;

let%expect_test "fold_deep folds children before parent (post-order)" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el "p" [ Ax_ui.text "a" ]
      ; Ax_ui.el
          "section"
          [ Ax_ui.el "span" [ Ax_ui.text "b" ]; Ax_ui.el "span" [ Ax_ui.text "c" ] ]
      ]
  in
  let label n =
    match Ax_ui.tag n with
    | Some t -> t
    | None -> "text"
  in
  let order =
    Ax_ui.fold_deep (fun acc n -> label n :: acc) [] tree |> List.rev |> String.concat " "
  in
  let pre =
    Ax_ui.fold (fun acc n -> label n :: acc) [] tree |> List.rev |> String.concat " "
  in
  Printf.printf "deep: %s\npre:  %s\n" order pre;
  [%expect
    {|
      deep: text p text span text span section div
      pre:  div p text section span text span text
    |}]
;;

let%expect_test "filter_map_deep prunes nodes and subtrees bottom-up" =
  let tree =
    Ax_ui.el
      "div"
      [ Ax_ui.el
          "p"
          [ Ax_ui.text "keep"; Ax_ui.text "drop"; Ax_ui.el "b" [ Ax_ui.text "bold" ] ]
      ; Ax_ui.el "span" [ Ax_ui.text "gone" ]
      ; Ax_ui.el "em" [ Ax_ui.text "tail" ]
      ]
  in
  let prune n =
    match n with
    | Ax_html.Text s when s = "drop" -> None
    | Ax_html.El ("span", _, _) -> None
    | _ -> Some n
  in
  print_endline (Ax_ui.render (Ax_ui.filter_map_deep prune tree));
  print_endline (Ax_ui.render (Ax_ui.filter_map_deep (fun _ -> None) tree));
  [%expect
    {|
      <div><p>keep<b>bold</b></p><em>tail</em></div>
      <div><p>keepdrop<b>bold</b></p><span>gone</span><em>tail</em></div>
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

let%expect_test "get_attr reads first matching attribute" =
  let show name node =
    Printf.printf
      "%s=%s\n"
      name
      (match Ax_ui.get_attr "id" node with
       | Some v -> v
       | None -> "-")
  in
  show "text" (Ax_ui.text "x");
  show "plain" (Ax_ui.el "div" []);
  show "single" (Ax_ui.el "div" [] |> Ax_ui.attr "id" "a");
  show "dup" (Ax_ui.el "div" [] |> Ax_ui.attr "id" "first" |> Ax_ui.attr "id" "second");
  show "set" (Ax_ui.el "div" [] |> Ax_ui.attr "id" "old" |> Ax_ui.set_attr "id" "new");
  show "removed" (Ax_ui.el "div" [] |> Ax_ui.attr "id" "x" |> Ax_ui.remove_attr "id");
  [%expect
    {|
    text=-
    plain=-
    single=a
    dup=first
    set=new
    removed=-
    |}]
;;

let%expect_test "has_class checks class attribute tokens" =
  let el = Ax_ui.el "div" [] |> Ax_ui.attr "class" "box  active" in
  let styled = Ax_ui.with_style (Ax_style.class_ "card") el in
  let show name n = Printf.printf "%s=%b\n" name (Ax_ui.has_class name n) in
  List.iter (show "box") [ el ];
  List.iter (show "active") [ el ];
  List.iter (show "card") [ styled ];
  List.iter (show "missing") [ el ];
  List.iter (show "") [ el ];
  List.iter (show "box") [ Ax_ui.text "x"; Ax_ui.el "hr" [] ];
  [%expect
    {|
    box=true
    active=true
    card=true
    missing=false
    =false
    box=false
    box=false
    |}]
;;

let%expect_test "classes_of enumerates deduplicated class tokens" =
  let el =
    Ax_ui.el "div" []
    |> Ax_ui.attr "class" "box  active box"
    |> Ax_ui.with_style (Ax_style.classes [ "card"; "active" ])
  in
  let show name n =
    Printf.printf "%s=[%s]\n" name (String.concat "," (Ax_ui.classes_of n))
  in
  show "multi" el;
  show "plain" (Ax_ui.el "hr" []);
  show "text" (Ax_ui.text "x");
  [%expect
    {|
    multi=[box,active,card]
    plain=[]
    text=[]
    |}]
;;

let%expect_test "add_class merges tokens into a single class attr" =
  let base = Ax_ui.el "div" [] |> Ax_ui.attr "class" "box  active" in
  let layered = Ax_ui.with_style (Ax_style.class_ "card") base in
  let show name n = print_endline (name ^ ": " ^ Ax_ui.render n) in
  show "fresh" (Ax_ui.add_class "fresh" (Ax_ui.el "hr" []));
  show "plain" (Ax_ui.add_class "x" base);
  show "layered" (Ax_ui.add_class "fresh" layered);
  show "dup" (Ax_ui.add_class "box" base);
  show "text" (Ax_ui.add_class "x" (Ax_ui.text "t"));
  [%expect
    {|
    fresh: <hr class="fresh">
    plain: <div class="box active x"></div>
    layered: <div class="box active card fresh"></div>
    dup: <div class="box  active"></div>
    text: t
    |}]
;;

let%expect_test "remove_class drops tokens and cleans empty class" =
  let layered =
    Ax_ui.el "div" []
    |> Ax_ui.attr "class" "box  active"
    |> Ax_ui.with_style (Ax_style.class_ "card")
  in
  let show name n =
    Printf.printf
      "%s: [%s] has_active=%b\n"
      name
      (String.concat "," (Ax_ui.classes_of n))
      (Ax_ui.has_class "active" n)
  in
  show "multi" (Ax_ui.remove_class "active" layered);
  let emptied =
    Ax_ui.remove_class
      "box"
      (Ax_ui.remove_class "active" (Ax_ui.remove_class "card" layered))
  in
  show "last" emptied;
  Printf.printf
    "last_attr=%s\n"
    (match Ax_ui.get_attr "class" emptied with
     | Some v -> v
     | None -> "-");
  show "absent" (Ax_ui.remove_class "missing" layered);
  show "text" (Ax_ui.remove_class "x" (Ax_ui.text "t"));
  [%expect
    {|
    multi: [box,card] has_active=false
    last: [] has_active=false
    last_attr=-
    absent: [box,active,card] has_active=true
    text: [] has_active=false
    |}]
;;

let%expect_test "toggle_class flips membership via add/remove_class" =
  let layered =
    Ax_ui.el "div" []
    |> Ax_ui.attr "class" "box  active"
    |> Ax_ui.with_style (Ax_style.class_ "card")
  in
  let show name n =
    Printf.printf
      "%s: [%s] has_active=%b\n"
      name
      (String.concat "," (Ax_ui.classes_of n))
      (Ax_ui.has_class "active" n)
  in
  show "on" (Ax_ui.toggle_class "fresh" layered);
  let off = Ax_ui.toggle_class "active" layered in
  show "off" off;
  let emptied = Ax_ui.toggle_class "card" (Ax_ui.toggle_class "box" off) in
  show "empty" emptied;
  Printf.printf
    "empty_attr=%s\n"
    (match Ax_ui.get_attr "class" emptied with
     | Some v -> v
     | None -> "-");
  show "text" (Ax_ui.toggle_class "x" (Ax_ui.text "t"));
  [%expect
    {|
    on: [box,active,card,fresh] has_active=true
    off: [box,card] has_active=false
    empty: [] has_active=false
    empty_attr=-
    text: [] has_active=false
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

let%expect_test "signal make/get/set" =
  let count = Signal.make 0 in
  let label = Signal.make "idle" in
  Printf.printf "initial=%d label=%s\n" (Signal.get count) (Signal.get label);
  Signal.set count 41;
  Signal.set label "loading";
  Printf.printf "after=%d label=%s\n" (Signal.get count) (Signal.get label);
  Signal.set count (-1);
  Printf.printf "final=%d label=%s\n" (Signal.get count) (Signal.get label);
  [%expect
    {|
initial=0 label=idle
after=41 label=loading
final=-1 label=loading
|}]
;;

let%expect_test "signal update read-modify-write" =
  let count = Signal.make 10 in
  count |> Signal.update (fun n -> n + 5);
  Printf.printf "after_add=%d\n" (Signal.get count);
  count |> Signal.update (fun n -> n * 2);
  count |> Signal.update (fun n -> n - 3);
  Printf.printf "final=%d\n" (Signal.get count);
  [%expect
    {|
after_add=15
final=27
|}]
;;

let%expect_test "signal map derives eagerly through chains" =
  let src = Signal.make 1 in
  let dbl = src |> Signal.map (fun n -> n * 2) in
  let plus = dbl |> Signal.map (fun n -> n + 10) in
  Printf.printf "initial dbl=%d plus=%d\n" (Signal.get dbl) (Signal.get plus);
  Signal.set src 5;
  Printf.printf "after_set dbl=%d plus=%d\n" (Signal.get dbl) (Signal.get plus);
  src |> Signal.update (fun n -> n + 1);
  Printf.printf "after_update dbl=%d plus=%d\n" (Signal.get dbl) (Signal.get plus);
  [%expect
    {|
initial dbl=2 plus=12
after_set dbl=10 plus=20
after_update dbl=12 plus=22
|}]
;;

let%expect_test "signal subscribe order and coexistence with map" =
  let s = Signal.make 1 in
  let dbl = s |> Signal.map (fun n -> n * 2) in
  s |> Signal.subscribe (fun v -> Printf.printf "sub1=%d\n" v);
  s |> Signal.subscribe (fun _ -> Printf.printf "sub2 dbl=%d\n" (Signal.get dbl));
  print_endline "ready";
  Signal.set s 4;
  s |> Signal.update (fun n -> n + 1);
  [%expect
    {|
ready
sub1=4
sub2 dbl=8
sub1=5
sub2 dbl=10
|}]
;;

let%expect_test "format_routes validates and joins labels" =
  let show name r =
    match r with
    | Ok s -> Printf.printf "%s=Ok[%s]\n" name s
    | Error e -> Printf.printf "%s=Err[%s]\n" name e
  in
  show
    "valid"
    (Ax_ui.format_routes
       [ Ax_types.Method.Get, "/"
       ; Ax_types.Method.Post, "/users/:id"
       ; Ax_types.Method.Custom "PURGE", "/cache/*"
       ]);
  show "empty" (Ax_ui.format_routes []);
  show
    "invalid"
    (Ax_ui.format_routes
       [ Ax_types.Method.Get, "/ok"
       ; Ax_types.Method.Delete, "bad"
       ; Ax_types.Method.Get, "/also-bad"
       ]);
  [%expect
    {|
valid=Ok[GET /
POST /users/:id
PURGE /cache/*]
empty=Ok[]
invalid=Err[pattern must start with '/']
|}]
;;

let%expect_test "route table lookup with params" =
  let tbl =
    match
      Ax_ui.routes
        [ Ax_types.Method.Get, "/", "home"
        ; Ax_types.Method.Get, "/users/:id", "user"
        ; Ax_types.Method.Post, "/users", "create"
        ]
    with
    | Ok t -> t
    | Error e -> failwith e
  in
  let show name r =
    match r with
    | Ax_ui.Matched (v, p) ->
      Printf.printf
        "%s=Matched[%s id=%s]\n"
        name
        v
        (match Ax_router.Params.get p "id" with
         | Some x -> x
         | None -> "-")
    | Ax_ui.No_route -> Printf.printf "%s=No_route\n" name
    | Ax_ui.Method_not_allowed ms ->
      Printf.printf
        "%s=Method_not_allowed[%s]\n"
        name
        (String.concat "," (List.map Ax_types.Method.to_string ms))
  in
  show "root" (Ax_ui.route_lookup tbl Ax_types.Method.Get "/");
  show "param" (Ax_ui.route_lookup tbl Ax_types.Method.Get "/users/42");
  show "post" (Ax_ui.route_lookup tbl Ax_types.Method.Post "/users");
  show "miss" (Ax_ui.route_lookup tbl Ax_types.Method.Get "/nope");
  show "wrong_m" (Ax_ui.route_lookup tbl Ax_types.Method.Delete "/users/42");
  [%expect
    {|
root=Matched[home id=-]
param=Matched[user id=42]
post=Matched[create id=-]
miss=No_route
wrong_m=Method_not_allowed[GET]
|}]
;;

let%expect_test "routes rejects duplicates and bad patterns" =
  let show name r =
    match r with
    | Ok _ -> print_endline (name ^ "=Ok")
    | Error e -> Printf.printf "%s=Err[%s]\n" name e
  in
  show "dup" (Ax_ui.routes [ Ax_types.Method.Get, "/a", 1; Ax_types.Method.Get, "/a", 2 ]);
  show "badpat" (Ax_ui.routes [ Ax_types.Method.Get, "no-slash", 3 ]);
  [%expect
    {|
dup=Err[duplicate route]
badpat=Err[pattern must start with '/']
|}]
;;

let%expect_test "signal dispatch drives model and derived" =
  let step m = function
    | `Inc -> m + 1
    | `Dec -> m - 1
    | `Add n -> m + n
  in
  let model = Signal.make 0 in
  let parity = model |> Signal.map (fun n -> if n mod 2 = 0 then "even" else "odd") in
  `Inc |> Signal.dispatch step model;
  `Add 10 |> Signal.dispatch step model;
  `Dec |> Signal.dispatch step model;
  Printf.printf "model=%d parity=%s\n" (Signal.get model) (Signal.get parity);
  [%expect
    {|
model=10 parity=even
|}]
;;

let%expect_test "ax_ui nodes interoperate with ax_html" =
  let node =
    Ax_ui.el "div" [ Ax_ui.el "span" [ Ax_ui.text "hi" ] ] |> Ax_ui.attr "class" "box"
  in
  Printf.printf "ui=%s\n" (Ax_ui.render node);
  Printf.printf "html=%s\n" (Ax_html.render node);
  Printf.printf "same=%b\n" (Ax_ui.render node = Ax_html.render node);
  [%expect
    {|
ui=<div class="box"><span>hi</span></div>
html=<div class="box"><span>hi</span></div>
same=true
|}]
;;

let%expect_test "ax_ui with_style attaches class and style attrs" =
  let node =
    Ax_ui.el "div" [ Ax_ui.text "hi" ]
    |> Ax_ui.with_style (Ax_style.classes [ "card"; "wide" ])
    |> Ax_ui.with_style (Ax_style.style [ "color", "red" ])
  in
  print_endline (Ax_ui.render node);
  [%expect {|<div class="card wide" style="color: red">hi</div>|}]
;;

let%expect_test "ax_ui with_style Both emits class then style attrs" =
  let both =
    Ax_style.combine (Ax_style.class_ "card") (Ax_style.style [ "color", "red" ])
  in
  let node = Ax_ui.el "div" [ Ax_ui.text "hi" ] |> Ax_ui.with_style both in
  print_endline (Ax_ui.render node);
  [%expect {| <div class="card" style="color: red">hi</div> |}]
;;

let%expect_test "render_styled_page wraps style element and node" =
  let s = Ax_style.style [ "color", "red" ] in
  let node =
    Ax_ui.el "p" [ Ax_ui.text "hi" ]
    |> Ax_ui.with_style (Ax_style.class_ (Ax_style.hash_class s))
  in
  let r = Ax_ui.render_styled_page ~styles:[ s ] node in
  Printf.printf "status=%d\n" (Ax_types.Response.status_code r);
  print_endline (Ax_types.Body.contents (Ax_types.Response.body r));
  let plain = Ax_ui.render_styled_page ~styles:[] (Ax_ui.el "p" [ Ax_ui.text "hi" ]) in
  Printf.printf "empty_status=%d\n" (Ax_types.Response.status_code plain);
  print_endline (Ax_types.Body.contents (Ax_types.Response.body plain));
  [%expect
    {|
status=200
<div><style>.ax-ff64b768 { color: red; }</style><p class="ax-ff64b768">hi</p></div>
empty_status=200
<p>hi</p>
|}]
;;

let%expect_test "client_router navigates and reacts" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/", `Home
      ; Ax_types.Method.Get, "/users/:id", `User
      ; Ax_types.Method.Post, "/users", `Create
      ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/" in
  let show name =
    match Signal.get (Client_router.current router) with
    | Ax_ui.Matched (v, p) ->
      Printf.printf
        "%s=Matched[%s id=%s]\n"
        name
        (match v with
         | `Home -> "home"
         | `User -> "user"
         | `Create -> "create"
         | _ -> "?")
        (match Ax_router.Params.get p "id" with
         | Some s -> s
         | None -> "-")
    | Ax_ui.No_route -> Printf.printf "%s=No_route\n" name
    | Ax_ui.Method_not_allowed ms ->
      Printf.printf
        "%s=Method_not_allowed[%s]\n"
        name
        (String.concat "," (List.map Ax_types.Method.to_string ms))
  in
  Signal.subscribe (fun _ -> print_string "sub fired\n") (Client_router.current router);
  show "init";
  router |> Client_router.navigate Ax_types.Method.Get "/users/42";
  show "param";
  router |> Client_router.navigate Ax_types.Method.Post "/users";
  show "post";
  router |> Client_router.navigate Ax_types.Method.Delete "/users/42";
  show "wrong_m";
  router |> Client_router.navigate Ax_types.Method.Get "/nope";
  show "miss";
  [%expect
    {|
    init=Matched[home id=-]
    sub fired
    param=Matched[user id=42]
    sub fired
    post=Matched[create id=-]
    sub fired
    wrong_m=Method_not_allowed[GET]
    sub fired
    miss=No_route
    |}]
;;

let%expect_test "client_router matched projects route_result to option" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/", `Home; Ax_types.Method.Get, "/users/:id", `User ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/" in
  let m = Client_router.matched router in
  Printf.printf "shared=%b\n" (m == Client_router.matched router);
  let show tag =
    Printf.printf
      "%s=%s\n"
      tag
      (match Signal.get m with
       | Some `Home -> "home"
       | Some `User -> "user"
       | Some _ -> "?"
       | None -> "none")
  in
  show "init";
  router |> Client_router.navigate Ax_types.Method.Get "/users/9";
  show "user";
  router |> Client_router.navigate Ax_types.Method.Get "/nope";
  show "miss";
  router |> Client_router.navigate Ax_types.Method.Post "/users/9";
  show "mna";
  [%expect
    {|
    shared=true
    init=home
    user=user
    miss=none
    mna=none
    |}]
;;

let%expect_test "client_router back/forward history navigation" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/a", `A
      ; Ax_types.Method.Get, "/b", `B
      ; Ax_types.Method.Get, "/c", `C
      ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/a" in
  let path () = snd (Signal.get (Client_router.request router)) in
  let flags () =
    Printf.printf
      "back=%b fwd=%b path=%s\n"
      (Client_router.can_go_back router)
      (Client_router.can_go_forward router)
      (path ())
  in
  router |> Client_router.navigate Ax_types.Method.Get "/b";
  router |> Client_router.navigate Ax_types.Method.Get "/c";
  flags ();
  Client_router.back router;
  flags ();
  Client_router.back router;
  flags ();
  Client_router.back router;
  flags ();
  Client_router.forward router;
  flags ();
  router |> Client_router.navigate Ax_types.Method.Get "/b";
  flags ();
  [%expect
    {|
    back=true fwd=false path=/c
    back=true fwd=true path=/b
    back=false fwd=true path=/a
    back=false fwd=true path=/a
    back=true fwd=true path=/b
    back=true fwd=false path=/b
    |}]
;;

let%expect_test "client_router replace bypasses history recording" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/a", `A
      ; Ax_types.Method.Get, "/b", `B
      ; Ax_types.Method.Get, "/c", `C
      ; Ax_types.Method.Get, "/d", `D
      ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/a" in
  let path () = snd (Signal.get (Client_router.request router)) in
  let flags () =
    Printf.printf
      "back=%b fwd=%b path=%s\n"
      (Client_router.can_go_back router)
      (Client_router.can_go_forward router)
      (path ())
  in
  router |> Client_router.navigate Ax_types.Method.Get "/b";
  router |> Client_router.navigate Ax_types.Method.Get "/c";
  router |> Client_router.replace Ax_types.Method.Get "/d";
  flags ();
  Client_router.back router;
  flags ();
  Client_router.forward router;
  flags ();
  [%expect
    {|
    back=true fwd=false path=/d
    back=true fwd=true path=/b
    back=true fwd=false path=/d
    |}]
;;

let%expect_test "client_router path and method project request" =
  let tbl =
    Ax_ui.routes [ Ax_types.Method.Get, "/a", `A; Ax_types.Method.Get, "/b", `B ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/a" in
  let path_sig = Client_router.path router in
  let method_sig = Client_router.http_method router in
  let show tag =
    Printf.printf
      "%s: %s %s\n"
      tag
      (Ax_types.Method.to_string (Signal.get method_sig))
      (Signal.get path_sig)
  in
  Printf.printf "shared=%b\n" (path_sig == Client_router.path router);
  show "init";
  router |> Client_router.navigate Ax_types.Method.Get "/b";
  show "get_b";
  router |> Client_router.navigate Ax_types.Method.Post "/a";
  show "post_a";
  Client_router.back router;
  show "back";
  [%expect
    {|
    shared=true
    init: GET /a
    get_b: GET /b
    post_a: POST /a
    back: GET /b
    |}]
;;

let%expect_test "client_router params projects matched route params" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/", `Home
      ; Ax_types.Method.Get, "/users/:id", `User
      ; Ax_types.Method.Get, "/users/:id/posts/:pid", `Post
      ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/users/42" in
  let ps = Client_router.params router in
  let show tag =
    Printf.printf
      "%s: id=%s pid=%s\n"
      tag
      (match Ax_router.Params.get (Signal.get ps) "id" with
       | Some s -> s
       | None -> "-")
      (match Ax_router.Params.get (Signal.get ps) "pid" with
       | Some s -> s
       | None -> "-")
  in
  Printf.printf "shared=%b\n" (ps == Client_router.params router);
  show "init";
  router |> Client_router.navigate Ax_types.Method.Get "/users/7/posts/9";
  show "post";
  router |> Client_router.navigate Ax_types.Method.Get "/";
  show "home";
  router |> Client_router.navigate Ax_types.Method.Get "/nope";
  show "miss";
  [%expect
    {|
    shared=true
    init: id=42 pid=-
    post: id=7 pid=9
    home: id=- pid=-
    miss: id=- pid=-
    |}]
;;

let%expect_test "client_router can_go_*_signal track history reactively" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/a", `A
      ; Ax_types.Method.Get, "/b", `B
      ; Ax_types.Method.Get, "/c", `C
      ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/a" in
  let back_sig = Client_router.can_go_back_signal router in
  let fwd_sig = Client_router.can_go_forward_signal router in
  Printf.printf "init back=%b fwd=%b\n" (Signal.get back_sig) (Signal.get fwd_sig);
  back_sig |> Signal.subscribe (fun b -> Printf.printf "  back_sig -> %b\n" b);
  fwd_sig |> Signal.subscribe (fun f -> Printf.printf "  fwd_sig -> %b\n" f);
  router |> Client_router.navigate Ax_types.Method.Get "/b";
  router |> Client_router.navigate Ax_types.Method.Get "/c";
  Client_router.back router;
  Client_router.back router;
  Client_router.forward router;
  router |> Client_router.navigate Ax_types.Method.Get "/b";
  Printf.printf "final back=%b fwd=%b\n" (Signal.get back_sig) (Signal.get fwd_sig);
  [%expect
    {|
    init back=false fwd=false
      back_sig -> true
      fwd_sig -> true
      back_sig -> false
      back_sig -> true
      fwd_sig -> false
    final back=true fwd=false
    |}]
;;

let%expect_test "route_response maps route_result to Response.t" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/users/:id", `User; Ax_types.Method.Get, "/about", `About ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/users/7" in
  let view _ params =
    let id =
      match Ax_router.Params.get params "id" with
      | Some s -> s
      | None -> "-"
    in
    Ax_ui.el "h1" [ Ax_ui.text ("user " ^ id) ]
  in
  let fallback = function
    | Ax_ui.No_route -> Ax_ui.el "p" [ Ax_ui.text "not found" ]
    | Ax_ui.Method_not_allowed _ -> Ax_ui.el "p" [ Ax_ui.text "method not allowed" ]
    | Ax_ui.Matched _ -> assert false
  in
  let styles = [ Ax_style.style [ "color", "red" ] ] in
  let show name r =
    let resp = r |> Ax_ui.route_response ~styles ~view ~fallback in
    Printf.printf "%s status=%d\n" name (Ax_types.Response.status_code resp);
    print_endline (Ax_types.Body.contents (Ax_types.Response.body resp))
  in
  show "matched" (Signal.get (Client_router.current router));
  router |> Client_router.navigate Ax_types.Method.Get "/nope";
  show "no_route" (Signal.get (Client_router.current router));
  router |> Client_router.navigate Ax_types.Method.Post "/users/7";
  show "mna" (Signal.get (Client_router.current router));
  [%expect
    {|
    matched status=200
    <div><style>.ax-ff64b768 { color: red; }</style><h1>user 7</h1></div>
    no_route status=404
    <div><style>.ax-ff64b768 { color: red; }</style><p>not found</p></div>
    mna status=405
    <div><style>.ax-ff64b768 { color: red; }</style><p>method not allowed</p></div>
    |}]
;;

let%expect_test "client_router view mounts into ax_dom doc" =
  let tbl =
    Ax_ui.routes
      [ Ax_types.Method.Get, "/users/:id", `User; Ax_types.Method.Get, "/about", `About ]
    |> Result.get_ok
  in
  let router = Client_router.create tbl Ax_types.Method.Get "/users/7" in
  let card = Ax_style.style [ "color", "red" ] in
  let cls = Ax_style.class_ (Ax_style.hash_class card) in
  let view _ params =
    let id =
      match Ax_router.Params.get params "id" with
      | Some s -> s
      | None -> "-"
    in
    Ax_ui.el "h1" [ Ax_ui.text ("user " ^ id) ] |> Ax_ui.with_style cls
  in
  let fallback = function
    | Ax_ui.No_route -> Ax_ui.el "p" [ Ax_ui.text "not found" ]
    | Ax_ui.Method_not_allowed _ -> Ax_ui.el "p" [ Ax_ui.text "method not allowed" ]
    | Ax_ui.Matched _ -> assert false
  in
  let node_of_result = function
    | Ax_ui.Matched (v, p) -> view v p
    | r -> fallback r
  in
  let doc = ref (Ax_dom.create ()) in
  let show name =
    let node = node_of_result (Signal.get (Client_router.current router)) in
    doc := Ax_dom.mount "#app" node !doc;
    match Ax_dom.mounted_html "#app" !doc with
    | Some h -> Printf.printf "%s=%s\n" name h
    | None -> Printf.printf "%s=<unmounted>\n" name
  in
  show "matched";
  router |> Client_router.navigate Ax_types.Method.Get "/about";
  show "about";
  router |> Client_router.navigate Ax_types.Method.Get "/nope";
  show "no_route";
  router |> Client_router.navigate Ax_types.Method.Post "/users/9";
  show "mna";
  [%expect
    {|
    matched=<h1 class="ax-ff64b768">user 7</h1>
    about=<h1 class="ax-ff64b768">user -</h1>
    no_route=<p>not found</p>
    mna=<p>method not allowed</p>
    |}]
;;

let%expect_test "bind_dom mounts initially and re-mounts on set" =
  let count = Signal.make 1 in
  let doc = ref (Ax_dom.create ()) in
  let view n = Ax_ui.el "p" [ Ax_ui.text ("count=" ^ string_of_int n) ] in
  ignore (Ax_ui.bind_dom "#app" view count doc);
  let show tag =
    match Ax_dom.mounted_html "#app" !doc with
    | Some h -> Printf.printf "%s=%s\n" tag h
    | None -> Printf.printf "%s=<unmounted>\n" tag
  in
  show "init";
  Signal.set count 2;
  show "after_set";
  Signal.update (fun n -> n + 10) count;
  show "after_update";
  [%expect
    {|
    init=<p>count=1</p>
    after_set=<p>count=2</p>
    after_update=<p>count=12</p>
    |}]
;;

let%expect_test "bind_dom unbind stops re-mounts idempotently" =
  let count = Signal.make 0 in
  let doc = ref (Ax_dom.create ()) in
  let view n = Ax_ui.el "p" [ Ax_ui.text ("n=" ^ string_of_int n) ] in
  let binding = Ax_ui.bind_dom "#app" view count doc in
  let show tag =
    match Ax_dom.mounted_html "#app" !doc with
    | Some h -> Printf.printf "%s=%s\n" tag h
    | None -> Printf.printf "%s=<unmounted>\n" tag
  in
  show "init";
  Signal.set count 1;
  show "bound";
  Ax_ui.unbind binding;
  Signal.set count 2;
  show "after_unbind";
  Ax_ui.unbind binding;
  Signal.set count 3;
  show "after_unbind2";
  [%expect
    {|
    init=<p>n=0</p>
    bound=<p>n=1</p>
    after_unbind=<p>n=1</p>
    after_unbind2=<p>n=1</p>
    |}]
;;

let%expect_test "bind_with drives a custom backend and unbinds" =
  let backend =
    { Ax_ui.mount =
        (fun target node doc -> Printf.sprintf "%s=%s" target (Ax_ui.render node) :: doc)
    ; Ax_ui.unmount = (fun target doc -> Printf.sprintf "unmount=%s" target :: doc)
    }
  in
  let count = Signal.make 0 in
  let doc : string list ref = ref [] in
  let view n = Ax_ui.el "p" [ Ax_ui.text ("n=" ^ string_of_int n) ] in
  let binding = Ax_ui.bind_with backend "#app" view count doc in
  let show tag = Printf.printf "%s=[%s]\n" tag (String.concat ";" (List.rev !doc)) in
  show "init";
  Signal.set count 1;
  show "after_set";
  Ax_ui.unbind binding;
  Signal.set count 2;
  show "after_unbind";
  [%expect
    {|
    init=[#app=<p>n=0</p>]
    after_set=[#app=<p>n=0</p>;#app=<p>n=1</p>]
    after_unbind=[#app=<p>n=0</p>;#app=<p>n=1</p>]
    |}]
;;

let%expect_test "signal map2 derives from two sources" =
  let a = Signal.make 2 in
  let b = Signal.make 3 in
  let sum = Signal.map2 ( + ) a b in
  let prod = Signal.map2 ( * ) a b in
  let show tag =
    Printf.printf "%s: sum=%d prod=%d\n" tag (Signal.get sum) (Signal.get prod)
  in
  show "init";
  Signal.set a 5;
  show "set_a";
  Signal.set b 7;
  show "set_b";
  Signal.update (fun n -> n * 2) a;
  show "update_a";
  [%expect
    {|
    init: sum=5 prod=6
    set_a: sum=8 prod=15
    set_b: sum=12 prod=35
    update_a: sum=17 prod=70
    |}]
;;

let%expect_test "signal map2 converges on shared ancestor" =
  let src = Signal.make 1 in
  let double = Signal.map (fun n -> n * 2) src in
  let triple = Signal.map (fun n -> n * 3) src in
  let pair = Signal.map2 (fun x y -> x, y) double triple in
  let show tag =
    let x, y = Signal.get pair in
    Printf.printf "%s: (%d, %d)\n" tag x y
  in
  show "init";
  Signal.set src 4;
  show "after_set";
  [%expect
    {|
    init: (2, 3)
    after_set: (8, 12)
    |}]
;;

let%expect_test "signal map3 derives from three sources" =
  let a = Signal.make 1 in
  let b = Signal.make 2 in
  let c = Signal.make 3 in
  let total = Signal.map3 (fun x y z -> x + y + z) a b c in
  let show tag = Printf.printf "%s: total=%d\n" tag (Signal.get total) in
  show "init";
  Signal.set b 10;
  show "set_b";
  Signal.set c 30;
  Signal.update (fun n -> n + 1) a;
  show "set_c_update_a";
  [%expect
    {|
    init: total=6
    set_b: total=14
    set_c_update_a: total=42
    |}]
;;

let%expect_test "signal distinct suppresses eq-equal updates" =
  let src = Signal.make 1 in
  let d = Signal.distinct ( = ) src in
  let fires = ref 0 in
  Signal.subscribe
    (fun v ->
       incr fires;
       Printf.printf "fire=%d v=%d\n" !fires v)
    d;
  Signal.set src 1;
  Printf.printf "after_same fires=%d\n" !fires;
  Signal.set src 2;
  Printf.printf "after_diff fires=%d get=%d\n" !fires (Signal.get d);
  let parity = Signal.distinct (fun a b -> a mod 2 = b mod 2) src in
  Signal.subscribe (fun v -> Printf.printf "parity=%d\n" v) parity;
  Signal.set src 4;
  Signal.set src 5;
  [%expect
    {|
    after_same fires=0
    fire=1 v=2
    after_diff fires=1 get=2
    fire=2 v=4
    fire=3 v=5
    parity=5
    |}]
;;

let%expect_test "signal scan accumulates across source updates" =
  let src = Signal.make 0 in
  let total = Signal.scan ( + ) 0 src in
  let seen = Signal.scan (fun acc v -> v :: acc) [] src in
  let show tag =
    Printf.printf
      "%s: total=%d seen=%s\n"
      tag
      (Signal.get total)
      (String.concat "," (List.map string_of_int (Signal.get seen)))
  in
  show "init";
  Signal.set src 5;
  show "add5";
  Signal.update (fun n -> n + 3) src;
  show "add8";
  Signal.set src 8;
  show "same8";
  [%expect
    {|
    init: total=0 seen=
    add5: total=5 seen=5
    add8: total=13 seen=8,5
    same8: total=21 seen=8,8,5
    |}]
;;

let%expect_test "signal filter_map holds last value on None" =
  let src = Signal.make 0 in
  let valid = Signal.filter_map (fun n -> if n > 0 then Some n else None) (-1) src in
  let show tag = Printf.printf "%s: valid=%d\n" tag (Signal.get valid) in
  show "init";
  Signal.set src 5;
  show "five";
  Signal.set src (-3);
  show "neg";
  Signal.set src 0;
  show "zero";
  Signal.set src 7;
  show "seven";
  [%expect
    {|
    init: valid=-1
    five: valid=5
    neg: valid=5
    zero: valid=5
    seven: valid=7
    |}]
;;

let%expect_test "signal merge takes the most recently written source" =
  let s1 = Signal.make "a" in
  let s2 = Signal.make "x" in
  let m = Signal.merge s1 s2 in
  let show tag = Printf.printf "%s: m=%s\n" tag (Signal.get m) in
  show "init";
  Signal.set s1 "b";
  show "s1_b";
  Signal.set s2 "y";
  show "s2_y";
  s1 |> Signal.update (fun _ -> "c");
  show "s1_c";
  Signal.set s2 "z";
  show "s2_z";
  [%expect
    {|
    init: m=a
    s1_b: m=b
    s2_y: m=y
    s1_c: m=c
    s2_z: m=z
    |}]
;;

let%expect_test "signal zip pairs latest values of two sources" =
  let n = Signal.make 1 in
  let s = Signal.make "a" in
  let p = Signal.zip n s in
  let show tag =
    let i, t = Signal.get p in
    Printf.printf "%s: (%d,%s)\n" tag i t
  in
  show "init";
  Signal.set n 2;
  show "n2";
  Signal.set s "b";
  show "sb";
  n |> Signal.update (fun x -> x + 10);
  show "n12";
  [%expect
    {|
    init: (1,a)
    n2: (2,a)
    sb: (2,b)
    n12: (12,b)
    |}]
;;

let%expect_test "ax_ui set_attr and remove_attr facade" =
  let node =
    Ax_ui.el "div" []
    |> Ax_ui.attr "id" "a"
    |> Ax_ui.attr "class" "x"
    |> Ax_ui.attr "id" "dup"
    |> Ax_ui.set_attr "id" "b"
    |> Ax_ui.remove_attr "class"
  in
  print_endline (Ax_ui.render node);
  [%expect {| <div id="b"></div> |}]
;;

let%expect_test "mvu dispatch drains re-entrant commands FIFO" =
  let update msg (sum, seen) =
    match msg with
    | `Inc n ->
      ( (sum + n, seen @ [ "inc" ^ string_of_int n ])
      , [ `Work ("a" ^ string_of_int n); `Work ("b" ^ string_of_int n) ] )
    | `Tag s -> (sum, seen @ [ "tag:" ^ s ]), []
  in
  let exec (`Work n) emit =
    Printf.printf "exec-%s\n" n;
    emit (`Tag ("from" ^ n))
  in
  let t = Ax_ui.Mvu.create ~init:(fun () -> (0, []), [ `Work "init" ]) ~update ~exec in
  let show tag =
    let sum, seen = Ax_ui.Mvu.state t in
    Printf.printf "%s: sum=%d seen=[%s]\n" tag sum (String.concat "," seen)
  in
  show "create";
  Ax_ui.Mvu.dispatch t (`Inc 1);
  show "inc1";
  Ax_ui.Mvu.dispatch t (`Inc 2);
  show "inc2";
  [%expect
    {|
    exec-init
    create: sum=0 seen=[tag:frominit]
    exec-a1
    exec-b1
    inc1: sum=1 seen=[tag:frominit,inc1,tag:froma1,tag:fromb1]
    exec-a2
    exec-b2
    inc2: sum=3 seen=[tag:frominit,inc1,tag:froma1,tag:fromb1,inc2,tag:froma2,tag:fromb2]
    |}]
;;

let%expect_test "mvu model signal notifies subscribers on dispatch" =
  let fired = ref [] in
  let t =
    Ax_ui.Mvu.create
      ~init:(fun () -> 0, [])
      ~update:(fun msg m -> m + msg, [])
      ~exec:(fun _ _ -> ())
  in
  Signal.subscribe (fun v -> fired := v :: !fired) (Ax_ui.Mvu.model t);
  let model_sig = Ax_ui.Mvu.model t in
  Printf.printf "shared=%b\n" (model_sig == Ax_ui.Mvu.model t);
  Ax_ui.Mvu.dispatch t 5;
  Printf.printf "state=%d fired=%d\n" (Ax_ui.Mvu.state t) (List.length !fired);
  [%expect
    {|
    shared=true
    state=5 fired=1
    |}]
;;

let%expect_test "qcheck: mvu dispatch matches pure FIFO simulation" =
  let update sum n = if n <= 0 then sum + n, [] else sum + n, [ n - 1; n - 2 ] in
  let exec k emit = emit k in
  let simulate msgs =
    let q = Queue.create () in
    List.iter (fun m -> Queue.add m q) msgs;
    let sum = ref 0 in
    while not (Queue.is_empty q) do
      let n = Queue.pop q in
      let sum', cmds = update !sum n in
      sum := sum';
      List.iter (fun c -> Queue.add c q) cmds
    done;
    !sum
  in
  let test =
    QCheck.Test.make
      ~name:"mvu_fifo_simulation"
      (QCheck.list (QCheck.int_bound 5))
      (fun msgs ->
         let t =
           Ax_ui.Mvu.create
             ~init:(fun () -> 0, [])
             ~update:(fun msg model -> update model msg)
             ~exec
         in
         List.iter (Ax_ui.Mvu.dispatch t) msgs;
         Ax_ui.Mvu.state t = simulate msgs)
  in
  QCheck.Test.check_exn test;
  print_endline "qcheck ok";
  [%expect
    {|
qcheck ok
|}]
;;

let%expect_test "qcheck: mvu state equals pure update fold" =
  let test =
    QCheck.Test.make
      ~name:"mvu_pure_fold"
      (QCheck.list (QCheck.int_bound 100))
      (fun msgs ->
         let t =
           Ax_ui.Mvu.create
             ~init:(fun () -> 0, [])
             ~update:(fun n acc -> acc + n, [])
             ~exec:(fun _ _ -> ())
         in
         List.iter (Ax_ui.Mvu.dispatch t) msgs;
         Ax_ui.Mvu.state t = List.fold_left (fun a n -> a + n) 0 msgs)
  in
  QCheck.Test.check_exn test;
  print_endline "qcheck ok";
  [%expect
    {|
qcheck ok
|}]
;;

let%expect_test "pp_route_result prints all variants" =
  let tbl =
    match
      Ax_ui.routes
        [ Ax_types.Method.Get, "/", "home"
        ; Ax_types.Method.Get, "/users/:id", "user"
        ; Ax_types.Method.Post, "/users", "create"
        ]
    with
    | Ok t -> t
    | Error e -> failwith e
  in
  let show name r =
    let buf = Buffer.create 64 in
    let fmt = Format.formatter_of_buffer buf in
    Ax_ui.pp_route_result ~pp_value:(fun fmt v -> Format.pp_print_string fmt v) fmt r;
    Format.pp_print_flush fmt ();
    Printf.printf "%s=%s\n" name (Buffer.contents buf)
  in
  show "root" (Ax_ui.route_lookup tbl Ax_types.Method.Get "/");
  show "param" (Ax_ui.route_lookup tbl Ax_types.Method.Get "/users/42");
  show "post" (Ax_ui.route_lookup tbl Ax_types.Method.Post "/users");
  show "miss" (Ax_ui.route_lookup tbl Ax_types.Method.Get "/nope");
  show "wrong_m" (Ax_ui.route_lookup tbl Ax_types.Method.Delete "/users/42");
  [%expect
    {|
    root=Matched (home, Params.of_list [])
    param=Matched (user, Params.of_list [("id", "42")])
    post=Matched (create, Params.of_list [])
    miss=No_route
    wrong_m=Method_not_allowed [GET]
    |}]
;;

let%expect_test "route_result printers: default and debug string" =
  let matched = Ax_ui.Matched ("user", Ax_router.Params.empty) in
  let no_route = Ax_ui.No_route in
  let mma = Ax_ui.Method_not_allowed [ Ax_types.Method.Get; Ax_types.Method.Post ] in
  print_endline (Ax_ui.route_result_to_debug_string matched);
  print_endline (Ax_ui.route_result_to_debug_string ~pp_value:(fun v -> v) matched);
  print_endline (Ax_ui.route_result_to_debug_string no_route);
  print_endline (Ax_ui.route_result_to_debug_string mma);
  let buf = Buffer.create 64 in
  let fmt = Format.formatter_of_buffer buf in
  Ax_ui.pp_route_result fmt matched;
  Format.pp_print_flush fmt ();
  print_endline (Buffer.contents buf);
  [%expect
    {|
    Matched (<value>, Params.of_list [])
    Matched (user, Params.of_list [])
    No_route
    Method_not_allowed [GET; POST]
    Matched (<value>, Params.of_list [])
    |}]
;;
