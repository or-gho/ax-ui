type 'a t =
  { request : (Ax_types.Method.t * string) Signal.t
  ; current : 'a Ax_ui.route_result Signal.t
  ; history : int Signal.t
  ; mutable back_ok : bool Signal.t
  ; mutable fwd_ok : bool Signal.t
  ; mutable back : (Ax_types.Method.t * string) list
  ; mutable fwd : (Ax_types.Method.t * string) list
  }

let create routes meth path =
  let request = Signal.make (meth, path) in
  let current = Signal.map (fun (m, p) -> Ax_ui.route_lookup routes m p) request in
  let history = Signal.make 0 in
  let r =
    { request
    ; current
    ; history
    ; back_ok = Signal.make false
    ; fwd_ok = Signal.make false
    ; back = []
    ; fwd = []
    }
  in
  r.back_ok <- Signal.distinct ( = ) (Signal.map (fun _ -> r.back <> []) history);
  r.fwd_ok <- Signal.distinct ( = ) (Signal.map (fun _ -> r.fwd <> []) history);
  r
;;

let request r = r.request
let current r = r.current
let bump_history r = Signal.update (fun n -> n + 1) r.history

let navigate meth path r =
  r.back <- Signal.get r.request :: r.back;
  r.fwd <- [];
  bump_history r;
  Signal.set r.request (meth, path)
;;

let replace meth path r = Signal.set r.request (meth, path)
let can_go_back r = r.back <> []
let can_go_forward r = r.fwd <> []
let can_go_back_signal r = r.back_ok
let can_go_forward_signal r = r.fwd_ok

let back r =
  match r.back with
  | [] -> ()
  | (m, p) :: rest ->
    r.fwd <- Signal.get r.request :: r.fwd;
    r.back <- rest;
    bump_history r;
    Signal.set r.request (m, p)
;;

let forward r =
  match r.fwd with
  | [] -> ()
  | (m, p) :: rest ->
    r.back <- Signal.get r.request :: r.back;
    r.fwd <- rest;
    bump_history r;
    Signal.set r.request (m, p)
;;

let matched r =
  Signal.map
    (function
      | Ax_ui.Matched (v, _) -> Some v
      | Ax_ui.No_route | Ax_ui.Method_not_allowed _ -> None)
    r.current
;;
