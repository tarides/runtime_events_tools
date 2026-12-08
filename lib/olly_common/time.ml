let now_int64_ns () = Timestamp.(get_current () |> to_int64)
let now_float_s () = (now_int64_ns () |> Int64.to_float) /. 1_000_000_000.0
let stop_check_interval = 0.05

(* equivalent to [Unix.sleepf] but swallows [Unix.EINTR] and returns,
    potentially before [interval] has expired *)
let sleep_no_eintr interval =
  try Unix.sleepf interval with Unix.Unix_error (Unix.EINTR, _, _) -> ()

let sleep_at_least ?stop_flag interval =
  let get_flag =
    match stop_flag with
    | None -> fun () -> false
    | Some f -> fun () -> Atomic.get f
  in
  let deadline = now_float_s () +. interval in
  let rec sleep_until_deadline () =
    let remaining = deadline -. now_float_s () in
    if remaining > 0.0 && not (get_flag ()) then (
      sleep_no_eintr (Float.min remaining stop_check_interval);
      sleep_until_deadline ())
  in
  sleep_until_deadline ()
