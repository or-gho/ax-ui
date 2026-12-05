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

let%expect_test "ax_style gap and pad spacing tokens" =
  List.iter
    (fun (name, t) -> Printf.printf "%s=%s\n" name (Ax_style.value t))
    [ "gap0", Ax_style.gap 0; "gap2", Ax_style.gap 2; "pad4", Ax_style.pad 4 ];
  [%expect
    {|
    gap0=gap: 0px
    gap2=gap: 8px
    pad4=padding: 16px
    |}]
;;

let%expect_test "ax_style density presets" =
  List.iter
    (fun (name, t) -> Printf.printf "%s=%s\n" name (Ax_style.value t))
    [ "compact", Ax_style.density Ax_style.Compact
    ; "comfortable", Ax_style.density Ax_style.Comfortable
    ; "spacious", Ax_style.density Ax_style.Spacious
    ];
  [%expect
    {|
    compact=padding: 4px 8px; font-size: 12px; line-height: 1.25
    comfortable=padding: 8px 12px; font-size: 14px; line-height: 1.5
    spacious=padding: 16px 24px; font-size: 16px; line-height: 1.6
    |}]
;;

let%expect_test "ax_style surface presets" =
  List.iter
    (fun (name, t) -> Printf.printf "%s=%s\n" name (Ax_style.value t))
    [ "card", Ax_style.surface Ax_style.Card
    ; "muted", Ax_style.surface Ax_style.Muted
    ; "raised", Ax_style.surface Ax_style.Raised
    ];
  [%expect
    {|
    card=background: #ffffff; border: 1px solid #e5e7eb; border-radius: 8px
    muted=background: #f9fafb; border: 1px solid #e5e7eb
    raised=background: #ffffff; box-shadow: 0 1px 3px rgba(0, 0, 0, 0.12); border-radius: 8px
    |}]
;;

let%expect_test "ax_style tone presets" =
  List.iter
    (fun (name, t) -> Printf.printf "%s=%s\n" name (Ax_style.value t))
    [ "neutral", Ax_style.tone Ax_style.Neutral
    ; "accent", Ax_style.tone Ax_style.Accent
    ; "info", Ax_style.tone Ax_style.Info
    ; "danger", Ax_style.tone Ax_style.Danger
    ; "success", Ax_style.tone Ax_style.Success
    ; "warning", Ax_style.tone Ax_style.Warning
    ];
  [%expect
    {|
    neutral=color: #1f2937
    accent=color: #2563eb
    info=color: #0284c7
    danger=color: #dc2626
    success=color: #16a34a
    warning=color: #d97706
    |}]
;;

let%expect_test "ax_style presets compose via combine into stylesheet" =
  let card =
    Ax_style.combine
      (Ax_style.surface Ax_style.Card)
      (Ax_style.combine
         (Ax_style.density Ax_style.Comfortable)
         (Ax_style.tone Ax_style.Accent))
  in
  let gap_row = Ax_style.combine (Ax_style.gap 2) (Ax_style.pad 1) in
  List.iter (fun (k, v) -> Printf.printf "%s=%s\n" k v) (Ax_style.attrs card);
  print_endline (Ax_style.stylesheet [ card; gap_row ]);
  [%expect
    {|
    style=background: #ffffff; border: 1px solid #e5e7eb; border-radius: 8px; padding: 8px 12px; font-size: 14px; line-height: 1.5; color: #2563eb
    .ax-026a10cf { background: #ffffff; border: 1px solid #e5e7eb; border-radius: 8px; padding: 8px 12px; font-size: 14px; line-height: 1.5; color: #2563eb; }
    .ax-5ffc7859 { gap: 8px; padding: 4px; }
    |}]
;;

let%expect_test "ax_style spacing precondition asserts" =
  let check n =
    try
      ignore (Ax_style.gap n);
      "no-assert"
    with
    | Assert_failure _ -> "assert"
  in
  Printf.printf "neg=%s big=%s ok=%s\n" (check (-1)) (check 65) (check 4);
  [%expect {| neg=assert big=assert ok=no-assert |}]
;;

let%expect_test "ax_style button default recipe" =
  let b = Ax_style.button () in
  List.iter (fun (k, v) -> Printf.printf "%s=%s\n" k v) (Ax_style.attrs b);
  [%expect
    {|
    style=display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px solid #2563eb; border-radius: 8px; font-weight: 500; cursor: pointer; user-select: none; color: #ffffff; background: #2563eb; padding: 8px 12px; font-size: 14px; line-height: 1.5
    |}]
;;

let%expect_test "ax_style button tone and density variants" =
  let ghost = Ax_style.button ~density:Ax_style.Compact ~tone:Ax_style.Neutral () in
  let info = Ax_style.button ~tone:Ax_style.Info () in
  let danger = Ax_style.button ~tone:Ax_style.Danger () in
  Printf.printf "ghost=%s\n" (Ax_style.value ghost);
  Printf.printf "info=%s\n" (Ax_style.value info);
  Printf.printf "danger=%s\n" (Ax_style.value danger);
  [%expect
    {|
    ghost=display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px solid #d1d5db; border-radius: 8px; font-weight: 500; cursor: pointer; user-select: none; color: #1f2937; background: transparent; padding: 4px 8px; font-size: 12px; line-height: 1.25
    info=display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px solid #0284c7; border-radius: 8px; font-weight: 500; cursor: pointer; user-select: none; color: #ffffff; background: #0284c7; padding: 8px 12px; font-size: 14px; line-height: 1.5
    danger=display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px solid #dc2626; border-radius: 8px; font-weight: 500; cursor: pointer; user-select: none; color: #ffffff; background: #dc2626; padding: 8px 12px; font-size: 14px; line-height: 1.5
    |}]
;;

let%expect_test "ax_style input default and card surface" =
  let i = Ax_style.input () in
  let card = Ax_style.input ~surface:Ax_style.Card ~density:Ax_style.Spacious () in
  Printf.printf "default=%s\n" (Ax_style.value i);
  Printf.printf "card=%s\n" (Ax_style.value card);
  [%expect
    {|
    default=background: #f9fafb; border: 1px solid #e5e7eb; padding: 8px 12px; font-size: 14px; line-height: 1.5; display: block; width: 100%; box-sizing: border-box; color: #1f2937; border-radius: 6px
    card=background: #ffffff; border: 1px solid #e5e7eb; border-radius: 8px; padding: 16px 24px; font-size: 16px; line-height: 1.6; display: block; width: 100%; box-sizing: border-box; color: #1f2937; border-radius: 6px
    |}]
;;

let%expect_test "ax_style badge default and accent tone" =
  let b = Ax_style.badge () in
  let a = Ax_style.badge ~tone:Ax_style.Accent () in
  Printf.printf "default=%s\n" (Ax_style.value b);
  Printf.printf "accent=%s\n" (Ax_style.value a);
  [%expect
    {|
    default=display: inline-flex; align-items: center; border: 1px solid #d1d5db; border-radius: 999px; font-weight: 600; letter-spacing: 0.02em; color: #1f2937; background: transparent; padding: 4px 8px; font-size: 12px; line-height: 1.25
    accent=display: inline-flex; align-items: center; border: 1px solid #2563eb; border-radius: 999px; font-weight: 600; letter-spacing: 0.02em; color: #ffffff; background: #2563eb; padding: 4px 8px; font-size: 12px; line-height: 1.25
    |}]
;;

let%expect_test "ax_style recipes emit stylesheet rules" =
  let css =
    Ax_style.stylesheet
      [ Ax_style.button ~tone:Ax_style.Success ()
      ; Ax_style.badge ~tone:Ax_style.Warning ()
      ; Ax_style.input ()
      ]
  in
  print_endline css;
  [%expect
    {|
    .ax-93bdf613 { display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px solid #16a34a; border-radius: 8px; font-weight: 500; cursor: pointer; user-select: none; color: #ffffff; background: #16a34a; padding: 8px 12px; font-size: 14px; line-height: 1.5; }
    .ax-4f1dbdb4 { display: inline-flex; align-items: center; border: 1px solid #d97706; border-radius: 999px; font-weight: 600; letter-spacing: 0.02em; color: #ffffff; background: #d97706; padding: 4px 8px; font-size: 12px; line-height: 1.25; }
    .ax-c0813dbc { background: #f9fafb; border: 1px solid #e5e7eb; padding: 8px 12px; font-size: 14px; line-height: 1.5; display: block; width: 100%; box-sizing: border-box; color: #1f2937; border-radius: 6px; }
    |}]
;;

let%expect_test "ax_style card default and variants" =
  let c = Ax_style.card () in
  let raised = Ax_style.card ~surface:Ax_style.Raised ~pad:2 () in
  Printf.printf "default=%s\n" (Ax_style.value c);
  Printf.printf "raised=%s\n" (Ax_style.value raised);
  [%expect
    {|
    default=background: #ffffff; border: 1px solid #e5e7eb; border-radius: 8px; padding: 16px
    raised=background: #ffffff; box-shadow: 0 1px 3px rgba(0, 0, 0, 0.12); border-radius: 8px; padding: 8px
    |}]
;;

let%expect_test "ax_style alert tones and density" =
  let n = Ax_style.alert () in
  let i = Ax_style.alert ~tone:Ax_style.Info ~density:Ax_style.Comfortable () in
  let d = Ax_style.alert ~tone:Ax_style.Danger ~density:Ax_style.Compact () in
  Printf.printf "neutral=%s\n" (Ax_style.value n);
  Printf.printf "info=%s\n" (Ax_style.value i);
  Printf.printf "danger=%s\n" (Ax_style.value d);
  [%expect
    {|
    neutral=display: flex; align-items: flex-start; gap: 8px; border: 1px solid #e5e7eb; border-radius: 6px; color: #374151; background: #f9fafb; padding: 8px 12px; font-size: 14px; line-height: 1.5
    info=display: flex; align-items: flex-start; gap: 8px; border: 1px solid #bae6fd; border-radius: 6px; color: #0369a1; background: #f0f9ff; padding: 8px 12px; font-size: 14px; line-height: 1.5
    danger=display: flex; align-items: flex-start; gap: 8px; border: 1px solid #fecaca; border-radius: 6px; color: #b91c1c; background: #fef2f2; padding: 4px 8px; font-size: 12px; line-height: 1.25
    |}]
;;

let%expect_test "ax_style card and alert emit stylesheet rules" =
  let css =
    Ax_style.stylesheet
      [ Ax_style.card ~surface:Ax_style.Muted ~pad:3 ()
      ; Ax_style.alert ~tone:Ax_style.Success ()
      ]
  in
  print_endline css;
  [%expect
    {|
    .ax-0fdec946 { background: #f9fafb; border: 1px solid #e5e7eb; padding: 12px; }
    .ax-c0150c64 { display: flex; align-items: flex-start; gap: 8px; border: 1px solid #bbf7d0; border-radius: 6px; color: #15803d; background: #f0fdf4; padding: 8px 12px; font-size: 14px; line-height: 1.5; }
    |}]
;;

let%expect_test "ax_style radius presets" =
  List.iter
    (fun (name, r) -> Printf.printf "%s=%s\n" name (Ax_style.value r))
    [ "sharp", Ax_style.radius Ax_style.Sharp
    ; "rounded", Ax_style.radius Ax_style.Rounded
    ; "pill", Ax_style.radius Ax_style.Pill
    ];
  [%expect
    {|
    sharp=border-radius: 0
    rounded=border-radius: 8px
    pill=border-radius: 999px
    |}]
;;

let%expect_test "ax_style font presets" =
  List.iter
    (fun (name, f) -> Printf.printf "%s=%s\n" name (Ax_style.value f))
    [ "sans", Ax_style.font Ax_style.Sans
    ; "serif", Ax_style.font Ax_style.Serif
    ; "mono", Ax_style.font Ax_style.Mono
    ];
  [%expect
    {|
    sans=font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif
    serif=font-family: Georgia, "Times New Roman", serif
    mono=font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace
    |}]
;;

let%expect_test "ax_style scale and line_height presets" =
  List.iter
    (fun (name, s) -> Printf.printf "%s=%s\n" name (Ax_style.value s))
    [ "small", Ax_style.scale Ax_style.Small
    ; "medium", Ax_style.scale Ax_style.Medium
    ; "large", Ax_style.scale Ax_style.Large
    ; "tight", Ax_style.line_height Ax_style.Tight
    ; "normal", Ax_style.line_height Ax_style.Normal
    ; "relaxed", Ax_style.line_height Ax_style.Relaxed
    ];
  [%expect
    {|
    small=font-size: 13px
    medium=font-size: 15px
    large=font-size: 18px
    tight=line-height: 1.25
    normal=line-height: 1.5
    relaxed=line-height: 1.75
    |}]
;;

let%expect_test "ax_style typography tokens compose with recipes" =
  let prose =
    Ax_style.combine
      (Ax_style.combine (Ax_style.font Ax_style.Sans) (Ax_style.scale Ax_style.Medium))
      (Ax_style.line_height Ax_style.Normal)
  in
  let pill_button =
    Ax_style.combine
      (Ax_style.button ~tone:Ax_style.Info ())
      (Ax_style.radius Ax_style.Pill)
  in
  Printf.printf "prose=%s\n" (Ax_style.value prose);
  Printf.printf "pill=%s\n" (Ax_style.value pill_button);
  print_endline (Ax_style.stylesheet [ prose; pill_button ]);
  [%expect
    {|
    prose=font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; font-size: 15px; line-height: 1.5
    pill=display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px solid #0284c7; border-radius: 8px; font-weight: 500; cursor: pointer; user-select: none; color: #ffffff; background: #0284c7; padding: 8px 12px; font-size: 14px; line-height: 1.5; border-radius: 999px
    .ax-4cf26e80 { font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; font-size: 15px; line-height: 1.5; }
    .ax-b57a02ee { display: inline-flex; align-items: center; justify-content: center; gap: 8px; border: 1px solid #0284c7; border-radius: 8px; font-weight: 500; cursor: pointer; user-select: none; color: #ffffff; background: #0284c7; padding: 8px 12px; font-size: 14px; line-height: 1.5; border-radius: 999px; }
    |}]
;;

let%expect_test "ax_style tokens emit custom properties and css_var refs" =
  let tk =
    Ax_style.tokens [ "--ax-accent", "#4f46e5"; "--ax-accent-contrast", "#ffffff" ]
  in
  let consumer =
    Ax_style.style
      [ "color", Ax_style.css_var "--ax-accent"
      ; "background", Ax_style.css_var "--ax-accent-contrast"
      ]
  in
  Printf.printf "tokens=%s\n" (Ax_style.value tk);
  Printf.printf "consumer=%s\n" (Ax_style.value consumer);
  print_endline (Ax_style.stylesheet [ tk; consumer ]);
  [%expect
    {|
    tokens=--ax-accent: #4f46e5; --ax-accent-contrast: #ffffff
    consumer=color: var(--ax-accent); background: var(--ax-accent-contrast)
    .ax-73ce857b { --ax-accent: #4f46e5; --ax-accent-contrast: #ffffff; }
    .ax-5c4ca7f2 { color: var(--ax-accent); background: var(--ax-accent-contrast); }
    |}]
;;

let%expect_test "ax_style themes emit token blocks with color-scheme" =
  List.iter
    (fun (name, th) ->
       let v = Ax_style.value (Ax_style.theme th) in
       Printf.printf "%s len=%d\n" name (String.length v);
       print_endline v)
    [ "light", Ax_style.Light; "dark", Ax_style.Dark; "warm", Ax_style.Warm ];
  print_endline (Ax_style.stylesheet [ Ax_style.theme Ax_style.Dark ]);
  [%expect
    {|
    light len=332
    --ax-bg: #f6f7f9; --ax-surface: #ffffff; --ax-surface-2: #eef0f4; --ax-border: #d8dce3; --ax-border-strong: #b9c0cc; --ax-text: #1a2230; --ax-text-muted: #5b6572; --ax-accent: #4f46e5; --ax-accent-contrast: #ffffff; --ax-shadow: 0 1px 2px rgb(16 24 40 / 6%), 0 4px 16px rgb(16 24 40 / 5%); --ax-code-bg: #eef0f4; color-scheme: light
    dark len=327
    --ax-bg: #0f141b; --ax-surface: #171e28; --ax-surface-2: #1f2937; --ax-border: #2c3747; --ax-border-strong: #3d4c61; --ax-text: #e6ebf2; --ax-text-muted: #93a1b5; --ax-accent: #818cf8; --ax-accent-contrast: #0f141b; --ax-shadow: 0 1px 2px rgb(0 0 0 / 40%), 0 8px 24px rgb(0 0 0 / 35%); --ax-code-bg: #10161f; color-scheme: dark
    warm len=332
    --ax-bg: #f4efe7; --ax-surface: #fbf8f2; --ax-surface-2: #efe7da; --ax-border: #ddd0bc; --ax-border-strong: #c7b394; --ax-text: #2d2418; --ax-text-muted: #6f6152; --ax-accent: #b45309; --ax-accent-contrast: #fbf8f2; --ax-shadow: 0 1px 2px rgb(80 60 30 / 8%), 0 4px 16px rgb(80 60 30 / 6%); --ax-code-bg: #efe7da; color-scheme: light
    .ax-41a57b8a { --ax-bg: #0f141b; --ax-surface: #171e28; --ax-surface-2: #1f2937; --ax-border: #2c3747; --ax-border-strong: #3d4c61; --ax-text: #e6ebf2; --ax-text-muted: #93a1b5; --ax-accent: #818cf8; --ax-accent-contrast: #0f141b; --ax-shadow: 0 1px 2px rgb(0 0 0 / 40%), 0 8px 24px rgb(0 0 0 / 35%); --ax-code-bg: #10161f; color-scheme: dark; }
    |}]
;;

let%expect_test "ax_style theme composes under combine and stays deterministic" =
  let dark = Ax_style.theme Ax_style.Dark in
  let card_on_dark = Ax_style.combine (Ax_style.card ~surface:Ax_style.Card ()) dark in
  let h1 = Ax_style.hash_class dark in
  let h2 = Ax_style.hash_class (Ax_style.theme Ax_style.Dark) in
  Printf.printf "hash-stable=%b composed=%s\n" (h1 = h2) (Ax_style.value card_on_dark);
  [%expect
    {|
    hash-stable=true composed=background: #ffffff; border: 1px solid #e5e7eb; border-radius: 8px; padding: 16px; --ax-bg: #0f141b; --ax-surface: #171e28; --ax-surface-2: #1f2937; --ax-border: #2c3747; --ax-border-strong: #3d4c61; --ax-text: #e6ebf2; --ax-text-muted: #93a1b5; --ax-accent: #818cf8; --ax-accent-contrast: #0f141b; --ax-shadow: 0 1px 2px rgb(0 0 0 / 40%), 0 8px 24px rgb(0 0 0 / 35%); --ax-code-bg: #10161f; color-scheme: dark
    |}]
;;
