type t =
  { doc : Ax_dom_js.doc ref
  ; mutable disposed : bool
  ; mutable bindings : Ax_ui.dom_binding list
  ; mutable cleanups : (unit -> unit) list
  }

let create () =
  let t =
    { doc = ref (Ax_dom_js.create ()); disposed = false; bindings = []; cleanups = [] }
  in
  assert ((not t.disposed) && Ax_dom_js.mounts !(t.doc) = []);
  t
;;

let on_dispose f t =
  assert (not t.disposed);
  let before = List.length t.cleanups in
  t.cleanups <- f :: t.cleanups;
  assert (List.length t.cleanups = before + 1)
;;

let mount_signal ~target view s t =
  assert ((not t.disposed) && String.trim target <> "");
  let before = List.length t.bindings in
  let b = Ax_ui.bind_with Ax_dom_js.dom_backend target view s t.doc in
  t.bindings <- b :: t.bindings;
  assert (List.length t.bindings = before + 1)
;;

let mount_node ~target s t = mount_signal ~target Fun.id s t

let dispose t =
  assert (not t.disposed);
  t.disposed <- true;
  List.iter Ax_ui.unbind t.bindings;
  List.iter (fun f -> f ()) t.cleanups;
  t.doc := Ax_dom_js.unmount_all !(t.doc);
  assert (t.disposed && Ax_dom_js.mounts !(t.doc) = [])
;;
