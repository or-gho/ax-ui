type 'a t =
  { mutable value : 'a
  ; mutable listeners : (unit -> unit) list
  }

let make v = { value = v; listeners = [] }
let get s = s.value

let set s v =
  s.value <- v;
  List.iter (fun l -> l ()) s.listeners
;;

let update f s = set s (f (get s))

let map f src =
  let dst = make (f (get src)) in
  let notify () = set dst (f (get src)) in
  src.listeners <- src.listeners @ [ notify ];
  dst
;;

let subscribe f s = s.listeners <- s.listeners @ [ (fun () -> f (get s)) ]
let dispatch step state msg = update (fun m -> step m msg) state
