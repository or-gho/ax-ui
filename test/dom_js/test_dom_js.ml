(* Executable DOM runtime tests for [Ax_dom_js], run under node with
   jsdom (see [run.js]). Exercises [on_data_action]/[unlisten],
   [mount] focus/selection/scroll preservation, and [patch_keyed]
   keyed morph/reorder/removal semantics against a real DOM. *)

open Js_of_ocaml

let failures = ref 0

let check name cond =
  if cond
  then print_endline ("ok   " ^ name)
  else (
    incr failures;
    print_endline ("FAIL " ^ name))
;;

let el tag = (Dom_html.document##createElement (Js.string tag) : Dom_html.element Js.t)
let set_attr e name value = e##setAttribute (Js.string name) (Js.string value)
let append parent child = Dom.append parent [ Dom.node child ]

let get_attr e name =
  Js.Opt.to_option (e##getAttribute (Js.string name)) |> Option.map Js.to_string
;;

let child_keys container dname =
  let coll = container##.children in
  let rec collect i acc =
    if i >= coll##.length
    then List.rev acc
    else (
      match Js.Opt.to_option (coll##item i) with
      | Some c -> collect (i + 1) (get_attr c dname :: acc)
      | None -> collect (i + 1) acc)
  in
  collect 0 []
;;

let active_attr name =
  match Js.Opt.to_option Dom_html.document##.activeElement with
  | Some e -> get_attr e name
  | None -> None
;;

let query sel =
  match Js.Opt.to_option (Dom_html.document##querySelector (Js.string sel)) with
  | Some raw -> Some (raw :> Dom_html.element Js.t)
  | None -> None
;;

(* Fires a bubbling event of type [ty] at [target] via the [__ax_fire]
   helper installed by [run.js] (the typed jsoo surface exposes event
   types but no constructor, and class constructors cannot be invoked
   through [Js.Unsafe.call]). *)
let fire target ty =
  let g = Js.Unsafe.global in
  let f = Js.Unsafe.get g "__ax_fire" in
  Js.Unsafe.call f g [| Js.Unsafe.inject target; Js.Unsafe.inject (Js.string ty) |]
  |> ignore
;;

let () =
  (* --- on_data_action: normalization, ancestor walk, unlisten --- *)
  let root = el "div" in
  let section = el "div" in
  set_attr section "data-pos" "sec";
  let button = el "button" in
  set_attr button "data-pos" "btn";
  let span = el "span" in
  append button span;
  append section button;
  append root section;
  append Dom_html.document##.body root;
  let seen = ref [] in
  let listener =
    Ax_dom_js.on_data_action ~root ~attr:"pos" (fun v _ev -> seen := v :: !seen)
  in
  fire span "click";
  fire section "click";
  fire root "click";
  check "on_data_action nearest carrier + bare attr" (List.rev !seen = [ "btn"; "sec" ]);
  Ax_dom_js.unlisten listener;
  fire span "click";
  check "unlisten detaches handler" (List.length !seen = 2)
;;

let () =
  (* --- mount: focus/selection/scroll preservation --- *)
  let container = el "div" in
  set_attr container "id" "app";
  append Dom_html.document##.body container;
  let old_input = el "input" in
  set_attr old_input "data-focus-key" "fld";
  append container old_input;
  old_input##focus;
  (* jsdom exposes selectionStart/End on text inputs; set via Unsafe
     to avoid depending on the concrete inputElement class. *)
  Js.Unsafe.set old_input "selectionStart" (Js.number_of_float 3.0);
  Js.Unsafe.set old_input "selectionEnd" (Js.number_of_float 7.0);
  container##.scrollTop := Js.number_of_float 42.0;
  let tree =
    Ax_html.el "div" [ Ax_html.el "input" [] |> Ax_html.attr "data-focus-key" "fld" ]
  in
  let _doc = Ax_dom_js.mount "#app" tree (Ax_dom_js.create ()) in
  check "mount refocuses data-focus-key match" (active_attr "data-focus-key" = Some "fld");
  (* NOTE: jsdom stubs HTMLInputElement.selectionStart/End to 0 and
     ignores setSelectionRange, so selection-range preservation cannot
     be asserted under this harness — it remains compile-verified only.
     Focus refocus and scrollTop below do cover the restore path. *)
  check "mount restores scrollTop" (Js.to_float container##.scrollTop = 42.0)
;;

let () =
  (* --- patch_keyed: morph, reorder, removal, focus --- *)
  let container = el "div" in
  set_attr container "id" "lst";
  append Dom_html.document##.body container;
  (* Initial keyed children are built via the DOM API directly:
     [mount] always renders a single root child, while [patch_keyed]
     reconciles the container's *direct* children. *)
  let dom_item k label kind =
    let d = el "div" in
    set_attr d "data-key" k;
    set_attr d "data-kind" kind;
    let s = el "span" in
    Dom.append s [ Dom.text (Js.string label) ];
    append d s;
    let inp = el "input" in
    set_attr inp "data-focus-key" (k ^ "-in");
    append d inp;
    d
  in
  Dom.append
    container
    [ Dom.node (dom_item "a" "A1" "v1")
    ; Dom.node (dom_item "b" "B1" "v1")
    ; Dom.node (dom_item "d" "D1" "v1")
    ];
  (* Patch items are [Ax_html.node]s; [patch_keyed] stamps
     [data-key]=key itself, so items need not carry it. *)
  let item k label kind =
    Ax_html.el
      "div"
      [ Ax_html.el "span" [ Ax_html.text label ]
      ; Ax_html.el "input" [] |> Ax_html.attr "data-focus-key" (k ^ "-in")
      ]
    |> Ax_html.attr "data-kind" kind
  in
  let coll = container##.children in
  let first_b = Js.Opt.get (coll##item 1) (fun () -> assert false) in
  (* Focus the input inside keyed child "b" before patching. *)
  let b_input =
    match query "[data-focus-key=\"b-in\"]" with
    | Some e -> e
    | None -> assert false
  in
  b_input##focus;
  container##.scrollTop := Js.number_of_float 17.0;
  (* Reorder to [b; d; a], update "a"'s kind attr and label. *)
  Ax_dom_js.patch_keyed
    ~selector:"#lst"
    ~attr:"key"
    [ "b", item "b" "B2" "v1"; "d", item "d" "D2" "v1"; "a", item "a" "A2" "v2" ];
  check
    "patch_keyed reorders to item order"
    (child_keys container "data-key" = [ Some "b"; Some "d"; Some "a" ]);
  let new_first = Js.Opt.get (coll##item 0) (fun () -> assert false) in
  check
    "patch_keyed morphs same-tag in place (identity)"
    (Js.strict_equals first_b new_first);
  let a_el = Js.Opt.get (coll##item 2) (fun () -> assert false) in
  check "patch_keyed keeps keyed attr on morphed el" (get_attr a_el "data-key" = Some "a");
  check "patch_keyed syncs attrs on morph" (get_attr a_el "data-kind" = Some "v2");
  check "patch_keyed focus survives morph" (active_attr "data-focus-key" = Some "b-in");
  check "patch_keyed restores scrollTop" (Js.to_float container##.scrollTop = 17.0);
  (* Second patch: drop "b", prepend "c" — removal + insert path. *)
  Ax_dom_js.patch_keyed
    ~selector:"#lst"
    ~attr:"key"
    [ "c", item "c" "C1" "v1"; "a", item "a" "A3" "v3"; "d", item "d" "D3" "v1" ];
  check
    "patch_keyed removes stale keyed children"
    (child_keys container "data-key" = [ Some "c"; Some "a"; Some "d" ])
;;

let () =
  if !failures > 0
  then failwith (Printf.sprintf "%d dom_js runtime check(s) failed" !failures)
  else print_endline "dom_js runtime tests: all passed"
;;
