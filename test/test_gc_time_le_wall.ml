(* Check that no domain spends more time in GC than it was alive, and that
   the overall GC overhead does not exceed 100% (eg, due to domain index 
   reuse, issue #35).
*)

open Olly_gc_stats

(* use [Result.get_ok'] once 5.4 is the lower bound *)
let ok_or_exn = function Ok r -> r | Error e -> failwith e

let () =
  let file = Sys.argv.(1) in
  In_channel.with_open_bin file @@ fun ch ->
  let reader = Bytesrw.Bytes.Reader.of_in_channel ch in
  let t =
    Jsont_bytesrw.decode ~locs:true ~file Json.Gc_stats.jsont reader
    |> ok_or_exn
  in
  let ok = ref true in
  List.iter
    (fun (i, (ds : Json.Gc_stats.domain_stat)) ->
      if ds.gc_time > ds.wall_time then begin
        Printf.eprintf "Domain %s: GC time %gs > wall time %gs\n" i ds.gc_time
          ds.wall_time;
        ok := false
      end)
    t.domain_stats;
  if t.gc_overhead > 100. then begin
    Printf.eprintf "GC overhead %g%% > 100%%\n" t.gc_overhead;
    ok := false
  end;
  if not !ok then exit 1
