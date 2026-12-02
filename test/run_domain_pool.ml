(* from https://github.com/tarides/runtime_events_tools/issues/35

   Spawn and join a pool of domains repeatedly, so that domain indices are
   reused by successive domains. *)

let work () =
  let acc = ref [] in
  for i = 1 to 300_000 do
    acc := Array.make 8 i :: !acc;
    if i mod 1000 = 0 then acc := []
  done;
  ignore (Sys.opaque_identity !acc)

let () =
  let rounds = int_of_string Sys.argv.(1) in
  for _ = 1 to rounds do
    let ds = Array.init 6 (fun _ -> Domain.spawn work) in
    Array.iter Domain.join ds
  done
