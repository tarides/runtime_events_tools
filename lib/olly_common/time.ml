let now_int64_ns () = Timestamp.(get_current () |> to_int64)
let now_float_s () = (now_int64_ns () |> Int64.to_float) /. 1_000_000_000.0

(* equivalent to [Unix.sleepf] but swallows [Unix.EINTR] and returns,
    potentially before [interval] has expired *)
let sleep_no_eintr interval =
  try Unix.sleepf interval with Unix.Unix_error (Unix.EINTR, _, _) -> ()

let sleep ?(stop_check_interval = 0.05) ?stop_flag duration =
  let get_flag stop_flag =
    match stop_flag with None -> false | Some f -> Atomic.get f
  in
  let rec sleep_for stop_flag ~start ~duration =
    if not (get_flag stop_flag) then begin
      sleep_no_eintr (Float.min duration stop_check_interval);
      let now = now_float_s () in
      let new_duration = start +. duration -. now in
      if new_duration > 0.0 then
        sleep_for stop_flag ~start:now ~duration:new_duration
    end
  in
  sleep_for stop_flag ~start:(now_float_s ()) ~duration
