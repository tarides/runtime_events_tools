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

let current_version = 3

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
