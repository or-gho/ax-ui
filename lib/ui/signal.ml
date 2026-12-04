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

let map2 f s1 s2 =
  let dst = make (f (get s1) (get s2)) in
  let notify () = set dst (f (get s1) (get s2)) in
  s1.listeners <- s1.listeners @ [ notify ];
  s2.listeners <- s2.listeners @ [ notify ];
  dst
;;

let map3 f s1 s2 s3 =
  let dst = make (f (get s1) (get s2) (get s3)) in
  let notify () = set dst (f (get s1) (get s2) (get s3)) in
  s1.listeners <- s1.listeners @ [ notify ];
  s2.listeners <- s2.listeners @ [ notify ];
  s3.listeners <- s3.listeners @ [ notify ];
  dst
;;

let distinct eq src =
  let dst = make (get src) in
  let notify () =
    let v = get src in
    if not (eq (get dst) v) then set dst v
  in
  src.listeners <- src.listeners @ [ notify ];
  dst
;;

let scan step init src =
  let dst = make init in
  let acc = ref init in
  let notify () =
    acc := step !acc (get src);
    set dst !acc
  in
  src.listeners <- src.listeners @ [ notify ];
  dst
;;

let filter_map f init src =
  let dst = make init in
  let notify () =
    match f (get src) with
    | Some v -> set dst v
    | None -> ()
  in
  src.listeners <- src.listeners @ [ notify ];
  dst
;;

let merge s1 s2 =
  let dst = make (get s1) in
  let notify src = set dst (get src) in
  s1.listeners <- s1.listeners @ [ (fun () -> notify s1) ];
  s2.listeners <- s2.listeners @ [ (fun () -> notify s2) ];
  dst
;;

let zip s1 s2 = map2 (fun a b -> a, b) s1 s2
let subscribe f s = s.listeners <- s.listeners @ [ (fun () -> f (get s)) ]
let dispatch step state msg = update (fun m -> step m msg) state
