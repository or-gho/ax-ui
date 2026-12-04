type 'a t =
  { request : (Ax_types.Method.t * string) Signal.t
  ; current : 'a Ax_ui.route_result Signal.t
  ; mutable back : (Ax_types.Method.t * string) list
  ; mutable fwd : (Ax_types.Method.t * string) list
  }

let create routes meth path =
  let request = Signal.make (meth, path) in
  let current = Signal.map (fun (m, p) -> Ax_ui.route_lookup routes m p) request in
  { request; current; back = []; fwd = [] }
;;

let request r = r.request
let current r = r.current

let navigate meth path r =
  r.back <- Signal.get r.request :: r.back;
  r.fwd <- [];
  Signal.set r.request (meth, path)
;;

let can_go_back r = r.back <> []
let can_go_forward r = r.fwd <> []

let back r =
  match r.back with
  | [] -> ()
  | (m, p) :: rest ->
    r.fwd <- Signal.get r.request :: r.fwd;
    r.back <- rest;
    Signal.set r.request (m, p)
;;

let forward r =
  match r.fwd with
  | [] -> ()
  | (m, p) :: rest ->
    r.back <- Signal.get r.request :: r.back;
    r.fwd <- rest;
    Signal.set r.request (m, p)
;;

let matched r =
  Signal.map
    (function
      | Ax_ui.Matched (v, _) -> Some v
      | Ax_ui.No_route | Ax_ui.Method_not_allowed _ -> None)
    r.current
;;
