type ('model, 'msg, 'cmd) t =
  { model : 'model Signal.t
  ; update : 'msg -> 'model -> 'model * 'cmd list
  ; exec : 'cmd -> ('msg -> unit) -> unit
  ; queue : 'msg Queue.t
  ; mutable in_dispatch : bool
  }

let rec drain t =
  if not (Queue.is_empty t.queue)
  then (
    process t (Queue.pop t.queue);
    drain t)

and process t msg =
  let model', cmds = t.update msg (Signal.get t.model) in
  Signal.set t.model model';
  List.iter (fun cmd -> t.exec cmd (dispatch t)) cmds

and dispatch t msg =
  if t.in_dispatch
  then Queue.add msg t.queue
  else (
    t.in_dispatch <- true;
    Fun.protect
      ~finally:(fun () -> t.in_dispatch <- false)
      (fun () ->
         process t msg;
         drain t))
;;

let create ~init ~update ~exec =
  let model0, init_cmds = init () in
  let t =
    { model = Signal.make model0
    ; update
    ; exec
    ; queue = Queue.create ()
    ; in_dispatch = false
    }
  in
  t.in_dispatch <- true;
  Fun.protect
    ~finally:(fun () -> t.in_dispatch <- false)
    (fun () ->
       List.iter (fun cmd -> exec cmd (dispatch t)) init_cmds;
       drain t);
  assert ((not t.in_dispatch) && Queue.is_empty t.queue);
  t
;;

let model t = t.model
let state t = Signal.get (model t)
