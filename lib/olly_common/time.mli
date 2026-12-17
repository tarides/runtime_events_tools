val now_int64_ns : unit -> int64
(** time in ns which should be impervious to system time changes *)

val now_float_s : unit -> float
(** as [now_int64_ns] but in seconds *)

val sleep_no_eintr : float -> unit
(** [Unix.sleepf] may not absorb [EINTR], depending on the current platform.
    [sleep_no_eintr] absorbs [EINTR] but may return early, if [EINTR] is sent.
*)

val sleep : ?stop_check_interval:float -> bool Atomic.t -> float -> unit
(** [sleep ~stop_check_interval stop_flag duration] sleeps for [duration]
    seconds, in slices of [stop_check_interval] seconds (by default 0.05s). For
    each slice, [stop_flag] is consulted, and if true, an early return is
    triggered. *)
