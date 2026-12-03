include Olly_gc_stats_common

let domain_major_words = Array.make number_domains 0

let live_stats () =
  let words = !domain_pools_words
  and live_words = !domain_pools_live_words
  and frag_words = !domain_pools_frag_words in
  let major_pools =
    Json.Gc_stats.
      {
        words;
        live_words;
        frag_words;
        wasted_words = words - live_words - frag_words;
      }
  and major_large_words = !domain_major_large_words in
  let heap_words = major_pools.words + major_large_words in
  Json.Gc_stats.
    {
      major_pools;
      major_large_words;
      heap_words;
      frag_wasted_percentage =
        100. *. float_of_int major_pools.wasted_words /. float_of_int heap_words;
    }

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
  Printf.fprintf oc "Total heap:\t %.0f\n" (!minor_words -. !promoted_words);
  Printf.fprintf oc "Total heap:\t %.0f\n"
    (!minor_words -. !promoted_words +. !major_words);
  Printf.fprintf oc "Minor heap:\t %.0f\n" !minor_words;
  Printf.fprintf oc "Major heap:\t %.0f\n" !major_words;
  Printf.fprintf oc "Promoted words:\t %.0f (%.2f%%)\n" !promoted_words
    (!promoted_words /. !minor_words *. 100.0);
  let live = live_stats () in
  Printf.fprintf oc "Occupancy:\t %d\n" live.heap_words;
  Printf.fprintf oc "Wasted words:\t %d (%.2f%%)\n"
    live.major_pools.wasted_words live.frag_wasted_percentage;
  Printf.fprintf oc "\n"

let print_per_domain_stats oc =
  Printf.fprintf oc "Per domain stats: \n";
  let data =
    ref [ [ "Domain"; "Total"; "Minor"; "Promoted"; "Major"; "Promoted(%)" ] ]
  in

  Array.iteri
    (fun i (domain_major_word, (domain_minor_word, domain_promoted_word)) ->
      if domain_major_word > 0 then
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
  print_table oc !data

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
      Seq.zip (Array.to_seq domain_elapsed_times) (Array.to_seq domain_gc_times)
      |> Seq.filter (fun (c, _) -> c > 0.)
      |> Seq.mapi (fun i (c, g) ->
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
        (Array.to_seq domain_major_words)
        (Seq.zip
           (Array.to_seq domain_minor_words)
           (Array.to_seq domain_promoted_words))
      |> Seq.filter (fun (domain_major_word, _) -> domain_major_word > 0)
      |> Seq.mapi
           (fun
             i (domain_major_word, (domain_minor_word, domain_promoted_word)) ->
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
        version = current_version;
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
            total_heap;
            minor_heap = !minor_words;
            major_heap = Some !major_words;
            promoted_words = !promoted_words;
            promoted_pct;
            live = Some (live_stats ());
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
    Printf.fprintf oc "Per domain stats:\n";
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
