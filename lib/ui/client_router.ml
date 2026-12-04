type 'a t =
  { request : (Ax_types.Method.t * string) Signal.t
  ; current : 'a Ax_ui.route_result Signal.t
  }

let create routes meth path =
  let request = Signal.make (meth, path) in
  let current = Signal.map (fun (m, p) -> Ax_ui.route_lookup routes m p) request in
  { request; current }
;;

let request r = r.request
let current r = r.current
let navigate meth path r = Signal.set r.request (meth, path)

let matched r =
  Signal.map
    (function
      | Ax_ui.Matched (v, _) -> Some v
      | Ax_ui.No_route | Ax_ui.Method_not_allowed _ -> None)
    r.current
;;
