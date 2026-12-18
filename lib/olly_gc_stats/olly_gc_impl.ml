module H = Hdr_histogram
module Ts = Runtime_events.Timestamp

type ts = {
  mutable start_time : float;
  mutable end_time : float;
  mutable reliable : bool;
}

let number_domains = Olly_common.Launch.max_domains

(* Running summary of GC pauses that fall outside the histogram's range. *)
type outliers = { mutable count : int; mutable total : int; mutable max : int }

let make_outliers () = { count = 0; total = 0; max = 0 }

let make_hist () =
  H.init ~lowest_discernible_value:10 ~highest_trackable_value:10_000_000_000
    ~significant_figures:3

(* Largest GC pause (in nanoseconds) the latency histogram can track. Pauses
   beyond this are summarised separately. This should be calculated through the hist implementation 
   and the concrete arguments in [make_hist] *)
let highest_trackable_value = 1 lsl 34

(* Mutable stats *)
let wall_time = { start_time = 0.; end_time = 0.; reliable = false }

let domain_times =
  (* mutable datastructure, use Array.init *)
  Array.init number_domains (fun _ ->
      { start_time = 0.; end_time = 0.; reliable = false })

(* Due to domain index reuse, [domain_completed_times.(i)] accumulates
   the lifetimes of the domains that occupied index [i] previously. *)
let domain_completed_times = Array.make number_domains 0.
let domain_gc_times = Array.make number_domains 0
let domain_minor_words = Array.make number_domains 0
let domain_promoted_words = Array.make number_domains 0
let minor_collections = ref 0
let major_collections = ref 0
let forced_major_collections = ref 0
let compactions = ref 0

(* conversions *)
let to_sec x = float_of_int x /. 1_000_000_000.
let ms ns = ns /. 1_000_000.
let mean_latency hist = H.mean hist |> ms

let elapsed t =
  if (not t.reliable) && t.start_time < Float.epsilon then 0.
  else
    let end_time =
      if t.reliable then t.end_time
      else
        Olly_common.Launch.events_done_timestamp_ns () |> Int64.to_int |> to_sec
    and start_time =
      if t.start_time < Float.epsilon then
        Olly_common.Launch.events_start_timestamp_ns ()
        |> Int64.to_int |> to_sec
      else t.start_time
    in
    end_time -. start_time

let domain_elapsed_times () =
  Array.mapi (fun i t -> domain_completed_times.(i) +. elapsed t) domain_times

let max_latency hist outliers =
  float_of_int (max (H.max hist) outliers.max) |> ms

let outlier_mean_ms outliers =
  if outliers.count = 0 then 0.
  else float_of_int outliers.total /. float_of_int outliers.count |> ms

(* Record [latency] into [hist], or, if it is too large for the histogram,
   fold it into [outliers]. A non-positive latency is normally never expected. *)
let record_latency hist outliers latency =
  if latency < 0 then invalid_arg "Negative latency";
  if not (H.record_value hist latency) then (
    outliers.count <- outliers.count + 1;
    outliers.total <- outliers.total + latency;
    if latency > outliers.max then outliers.max <- latency)

let set_end_time t ts =
  t.end_time <- ts;
  t.reliable <- t.end_time >= t.start_time

let lifecycle domain_id ts lifecycle_event _data =
  let ts = float_of_int Int64.(to_int @@ Ts.to_int64 ts) /. 1_000_000_000. in
  match lifecycle_event with
  | Runtime_events.EV_RING_START ->
      wall_time.start_time <- ts;
      domain_times.(domain_id).start_time <- ts
  | Runtime_events.EV_RING_STOP ->
      set_end_time wall_time ts;
      set_end_time domain_times.(domain_id) ts
  | Runtime_events.EV_DOMAIN_SPAWN ->
      let t = domain_times.(domain_id) in
      if t.reliable then begin
        (* The previous domain at this index terminated cleanly.
           Accumulate its lifetime before starting the new one. *)
        domain_completed_times.(domain_id) <-
          domain_completed_times.(domain_id) +. elapsed t;
        t.end_time <- 0.;
        t.reliable <- false
      end;
      t.start_time <- ts
  | Runtime_events.EV_DOMAIN_TERMINATE ->
      set_end_time domain_times.(domain_id) ts
  | _ -> ()

let print_table oc (data : string list list) =
  let column_widths =
    List.fold_left
      (fun widths row -> List.map2 max widths (List.map String.length row))
      (List.map String.length (List.hd data))
      (List.tl data)
  in
  let print_row row =
    let formatted_row =
      List.map2 (fun s w -> Printf.sprintf "%-*s" w s) row column_widths
    in
    Printf.fprintf oc "%s  \n" (String.concat "   " formatted_row)
  in

  List.iter print_row data

let is_gc_phase = function
  | Runtime_events.EV_MAJOR | Runtime_events.EV_STW_LEADER
  | Runtime_events.EV_STW_HANDLER | Runtime_events.EV_MINOR
  | Runtime_events.EV_INTERRUPT_REMOTE ->
      true
  | _ -> false

let stats_reliable () =
  let domain_times_reliable =
    domain_times
    |> Array.mapi (fun i t -> (i, t))
    |> Array.for_all (fun (i, t) ->
        if (not t.reliable) && elapsed t > 0. then begin
          Format.eprintf
            "[Olly] Warning: Domain %d: elapsed time was approximated: %gs. \
             Recorded start:%fs, stop:%fs@."
            i (elapsed t) t.start_time t.end_time;
          false
        end
        else true)
  in
  if not wall_time.reliable then
    Format.eprintf
      "[Olly] Warning: wall time was approximated, start:%fs, stop:%fs@."
      wall_time.start_time wall_time.end_time;
  (not @@ Olly_common.Launch.Lost_events.were_events_lost ())
  && domain_times_reliable && wall_time.reliable

let domain_major_words = Array.make number_domains 0

let print_global_allocation_stats oc =
  Printf.fprintf oc "GC allocations (in words): \n";
  let minor_words = ref 0.0 in
  let major_words = ref 0.0 in
  let promoted_words = ref 0.0 in
  Array.iteri
    (fun i v ->
      minor_words := !minor_words +. float_of_int v;
      major_words := !major_words +. float_of_int domain_major_words.(i);
      promoted_words :=
        !promoted_words +. float_of_int domain_promoted_words.(i))
    domain_minor_words;
  Printf.fprintf oc "Total heap:\t %.0f\n"
    (!minor_words -. !promoted_words +. !major_words);
  Printf.fprintf oc "Minor heap:\t %.0f\n" !minor_words;
  Printf.fprintf oc "Major heap:\t %.0f\n" !major_words;
  Printf.fprintf oc "Promoted words:\t %.0f (%.2f%%)\n" !promoted_words
    (!promoted_words /. !minor_words *. 100.0);
  Printf.fprintf oc "\n"

let print_per_domain_stats oc =
  Printf.fprintf oc "Per domain allocations:\n";
  let data =
    ref [ [ "Domain"; "Total"; "Minor"; "Promoted"; "Major"; "Promoted(%)" ] ]
  in

  Array.iteri
    (fun i (domain_major_word, (domain_minor_word, domain_promoted_word)) ->
      if domain_minor_word > 0 then
        data :=
          List.append !data
            [
              [
                string_of_int i;
                string_of_int
                  (domain_minor_word - domain_promoted_word + domain_major_word);
                string_of_int domain_minor_word;
                string_of_int domain_promoted_word;
                string_of_int domain_major_word;
                Printf.sprintf "%.2f"
                  (float_of_int domain_promoted_word
                  /. float_of_int domain_minor_word
                  *. 100.0);
              ];
            ])
    (Array.combine domain_minor_words domain_promoted_words
    |> Array.combine domain_major_words);
  print_table oc !data;
  Printf.fprintf oc "\n"

let print_percentiles json output hist outliers =
  let outlier_mean_ms = outlier_mean_ms outliers in
  let mean_latency = mean_latency hist in
  let max_latency = max_latency hist outliers in
  let percentiles =
    [|
      25.0;
      50.0;
      60.0;
      70.0;
      75.0;
      80.0;
      85.0;
      90.0;
      95.0;
      96.0;
      97.0;
      98.0;
      99.0;
      99.9;
      99.99;
      99.999;
      99.9999;
      100.0;
    |]
  in
  let oc = match output with Some s -> open_out s | None -> stderr in
  let real_time = elapsed wall_time in
  let total_gc_time = to_sec @@ Array.fold_left ( + ) 0 domain_gc_times in

  let total_cpu_time = ref 0. in
  let domain_elapsed_times = domain_elapsed_times () in
  let ap = Array.combine domain_elapsed_times domain_gc_times in
  Array.iteri
    (fun i (cpu_time, gc_time) ->
      if gc_time > 0 && cpu_time = 0. then
        Printf.fprintf stderr
          "[Olly] Warning: Domain %d has GC time but no CPU time\n" i
      else total_cpu_time := !total_cpu_time +. cpu_time)
    ap;

  let gc_overhead = total_gc_time /. !total_cpu_time *. 100. in
  let stddev_latency = H.stddev hist |> ms in
  let min_latency = float_of_int (H.min hist) |> ms in
  let minor_words = ref 0.0 in
  let major_words = ref 0.0 in
  let promoted_words = ref 0.0 in
  Array.iteri
    (fun i v ->
      minor_words := !minor_words +. float_of_int v;
      major_words := !major_words +. float_of_int domain_major_words.(i);
      promoted_words :=
        !promoted_words +. float_of_int domain_promoted_words.(i))
    domain_minor_words;
  let total_heap = !minor_words -. !promoted_words +. !major_words in
  let promoted_pct = !promoted_words /. !minor_words *. 100.0 in

  if json then
    let distr_latency =
      percentiles |> Array.to_seq
      |> Seq.map (fun percentile ->
          let value =
            H.value_at_percentile hist percentile |> float_of_int |> ms
          in
          (Printf.sprintf "%.4f" percentile, value))
      |> List.of_seq
    in
    let domain_stats =
      ap |> Array.to_seqi
      |> Seq.filter (fun (_, (c, _)) -> c > 0.)
      |> Seq.map (fun (i, (c, g)) ->
          ( string_of_int i,
            Json.Gc_stats.
              {
                wall_time = c;
                gc_time = to_sec g;
                gc_overhead = to_sec g *. 100. /. c;
              } ))
      |> List.of_seq
    in
    let domain_alloc_stats =
      Seq.zip
        (Array.to_seqi domain_major_words)
        (Seq.zip
           (Array.to_seq domain_minor_words)
           (Array.to_seq domain_promoted_words))
      |> Seq.filter (fun (_, (domain_minor_word, _)) -> domain_minor_word > 0)
      |> Seq.map
           (fun
             ((i, domain_major_word), (domain_minor_word, domain_promoted_word))
           ->
             ( string_of_int i,
               Json.Gc_stats.
                 {
                   total =
                     domain_minor_word - domain_promoted_word
                     + domain_major_word;
                   minor = domain_minor_word;
                   promoted = domain_promoted_word;
                   major = domain_major_word;
                   promoted_pct =
                     float_of_int domain_promoted_word
                     /. float_of_int domain_minor_word
                     *. 100.0;
                 } ))
      |> List.of_seq
    in
    Json.Gc_stats.
      {
        version = Json.current_version;
        wall_time = real_time;
        cpu_time = !total_cpu_time;
        gc_time = total_gc_time;
        gc_overhead;
        max_rss_kb = Olly_common.Process_poller.peak_rss ();
        high_watermark_rss_kb = Olly_common.Process_poller.high_watermark_rss ();
        domain_stats;
        mean_latency;
        stddev_latency;
        min_latency;
        max_latency;
        distr_latency;
        outliers =
          {
            count = outliers.count;
            mean_latency = outlier_mean_ms;
            max_latency = outliers.max |> float_of_int |> ms;
          };
        allocations =
          {
            total_heap = Some total_heap;
            minor_heap = !minor_words;
            major_heap = Some !major_words;
            promoted_words = !promoted_words;
            promoted_pct;
          };
        domain_alloc_stats = Some domain_alloc_stats;
        collections =
          {
            minor = !minor_collections;
            major = !major_collections;
            forced_major = !forced_major_collections;
            compactions = !compactions;
          };
        event_words_lost = Olly_common.Launch.Lost_events.event_words_lost ();
        stats_reliable = stats_reliable ();
        max_rss_excludes_ring =
          Olly_common.Process_poller.peak_rss_excludes_ring ();
      }
    |> Json.(print oc Gc_stats.jsont)
  else (
    Printf.fprintf oc "\n";
    Printf.fprintf oc "Execution times:\n";
    Printf.fprintf oc "Wall time (s):\t%.2f\n" real_time;
    Printf.fprintf oc "CPU time (s):\t%.2f\n" !total_cpu_time;
    Printf.fprintf oc "GC time (s):\t%.2f\n" total_gc_time;
    Printf.fprintf oc "GC overhead (%% of CPU time):\t%.2f%%\n" gc_overhead;
    Printf.fprintf oc "Max RSS (kB):\t%d%s\n"
      (Olly_common.Process_poller.peak_rss ())
      (if Olly_common.Process_poller.peak_rss_excludes_ring () then ""
       else "\t(includes the runtime events ring buffer)");
    Printf.fprintf oc "High watermark RSS (kB):\t%s\n"
      (let hwm_kb = Olly_common.Process_poller.high_watermark_rss () in
       if hwm_kb = -1 then "<unavailable>" else Int.to_string hwm_kb);
    Printf.fprintf oc "\n";
    Printf.fprintf oc "Per domain time:\n";
    let data = ref [ [ "Domain"; "Wall"; "GC(s)"; "GC(%)" ] ] in
    Array.iteri
      (fun i (c, g) ->
        if c > 0. then
          data :=
            List.append !data
              [
                [
                  string_of_int i;
                  Printf.sprintf "%.2f" c;
                  Printf.sprintf "%.2f" (to_sec g);
                  Printf.sprintf "%.2f" (to_sec g *. 100. /. c);
                ];
              ])
      (Array.combine domain_elapsed_times domain_gc_times);

    print_table oc !data;
    Printf.fprintf oc "\n";
    Printf.fprintf oc "GC latency profile:\n";
    Printf.fprintf oc "#[Mean (ms):\t%.2f,\t Stddev (ms):\t%.2f]\n" mean_latency
      stddev_latency;
    Printf.fprintf oc "#[Min (ms):\t%.2f,\t max (ms):\t%.2f]\n" min_latency
      max_latency;
    Printf.fprintf oc "\n";
    Printf.fprintf oc "Percentile \t Latency (ms)\n";
    Fun.flip Array.iter percentiles (fun p ->
        Printf.fprintf oc "%.4f \t %.2f\n" p
          (float_of_int (H.value_at_percentile hist p) |> ms));
    if outliers.count > 0 then
      Printf.fprintf oc
        "#[Beyond histogram (> %.0f ms):\t%d events,\t mean (ms):\t%.2f,\t max \
         (ms):\t%.2f]\n"
        (float_of_int highest_trackable_value |> ms)
        outliers.count outlier_mean_ms
        (float_of_int outliers.max |> ms);
    Printf.fprintf oc "\n";
    print_global_allocation_stats oc;
    print_per_domain_stats oc;
    Printf.fprintf oc "Minor Gen: %i collections\n" !minor_collections;
    Printf.fprintf oc "Major Gen: %i collections %i forced collections\n"
      !major_collections !forced_major_collections;
    Printf.fprintf oc "Compactions: %i\n" !compactions;
    Printf.fprintf oc "Stats reliable: %b\n" (stats_reliable ()))

let gc_stats ~ring_wait_timeout ~ring_wait_interval ~process_poller_sleep
    ~poll_sleep ~json ~output ~runtime_events_dir ~runtime_events_log_wsize
    exec_args =
  let current_event = Hashtbl.create 13 in
  let hist = make_hist () in
  let outliers = make_outliers () in
  let runtime_begin ring_id ts phase =
    (* The EV_EXPLICIT_GC_* spans wrap a user call to Gc.compact, Gc.major or
       Gc.full_major, and are emitted only on the domain that made the call, so
       they are counted whichever domain that is. EV_MINOR and EV_MAJOR_GC_STW
       below are global stop-the-world points that every live domain emits once
       per cycle, so counting ring 0 alone yields the cycle count. *)
    if phase == Runtime_events.EV_EXPLICIT_GC_COMPACT then incr compactions;

    if phase == Runtime_events.EV_MINOR && ring_id == 0 then
      incr minor_collections;

    (* Runtime_events.EV_MAJOR seems to correspond to any GC collection,
       be more specific and use stop-the-world phase done at the end of
       a major GC cycle *)
    if phase == Runtime_events.EV_MAJOR_GC_STW && ring_id == 0 then
      incr major_collections;

    if
      phase == Runtime_events.EV_EXPLICIT_GC_MAJOR
      || phase == Runtime_events.EV_EXPLICIT_GC_FULL_MAJOR
    then incr forced_major_collections;

    if is_gc_phase phase then
      match Hashtbl.find_opt current_event ring_id with
      | None -> Hashtbl.add current_event ring_id (phase, Ts.to_int64 ts)
      | _ -> ()
  in
  let runtime_end ring_id ts phase =
    match Hashtbl.find_opt current_event ring_id with
    | Some (saved_phase, saved_ts) when saved_phase = phase ->
        Hashtbl.remove current_event ring_id;
        let latency = Int64.to_int (Int64.sub (Ts.to_int64 ts) saved_ts) in
        record_latency hist outliers latency;
        domain_gc_times.(ring_id) <- domain_gc_times.(ring_id) + latency
    | _ -> ()
  in
  let runtime_counter =
    Gc_counters_shim.runtime_counter ~domain_minor_words ~domain_promoted_words
      ~domain_major_words
  in

  let open Olly_common.Launch in
  let on_success () = print_percentiles json output hist outliers in
  try
    `Ok
      (olly
         {
           runtime_begin;
           runtime_end;
           runtime_counter;
           lifecycle;
           on_success;
           process_poller_sleep;
           poll_sleep;
           runtime_events_dir;
           runtime_events_log_wsize;
           ring_wait_timeout;
           ring_wait_interval;
           extra = Fun.id;
           cleanup = (fun () -> ());
           sample_rss = true;
         }
         exec_args)
  with Fail msg -> `Error (false, msg)
