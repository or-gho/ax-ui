type doc = (string * Ax_html.node) list

let create () = []

let mount target node doc =
  assert (String.trim target <> "");
  (target, node) :: List.filter (fun (t, _) -> t <> target) doc
;;

let mounted_html target doc =
  match List.assoc_opt target doc with
  | Some node -> Some (Ax_html.render node)
  | None -> None
;;

let unmount target doc =
  assert (String.trim target <> "");
  List.filter (fun (t, _) -> t <> target) doc
;;

let mounts doc = doc

let update target f doc =
  assert (String.trim target <> "");
  List.map (fun (t, n) -> if t = target then t, f n else t, n) doc
;;
