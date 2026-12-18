let now_int64_ns () = Timestamp.(get_current () |> to_int64)
let now_float_s () = (now_int64_ns () |> Int64.to_float) /. 1_000_000_000.0

(* equivalent to [Unix.sleepf] but swallows [Unix.EINTR] and returns,
    potentially before [interval] has expired *)
let sleep_no_eintr interval =
  try Unix.sleepf interval with Unix.Unix_error (Unix.EINTR, _, _) -> ()

let get_flag stop_flag =
  match stop_flag with None -> false | Some f -> Atomic.get f

let sleep ?(stop_check_interval = 0.05) ?stop_flag duration =
  let rec sleep_for ~start ~remainder =
    if not (get_flag stop_flag) then begin
      sleep_no_eintr (Float.min duration stop_check_interval);
      let now = now_float_s () in
      let remainder = start +. remainder -. now in
      if remainder > 0.0 then sleep_for ~start:now ~remainder
    end
  in
  sleep_for ~start:(now_float_s ()) ~remainder:duration

let rec poll_until_some ?(stop_check_interval = 0.05) ?stop_flag interval f =
  let start = now_float_s () in
  if get_flag stop_flag then None
  else
    match f () with
    | Some _ as some -> some
    | None ->
        let remainder = start +. interval -. now_float_s () in
        if remainder > 0. then sleep ~stop_check_interval ?stop_flag remainder;
        poll_until_some ~stop_check_interval ?stop_flag interval f

let poll_until ?(stop_check_interval = 0.05) ?stop_flag interval f =
  poll_until_some ~stop_check_interval ?stop_flag interval (fun () ->
      if f () then Some () else None)
  |> ignore
