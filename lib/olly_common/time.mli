val now_int64_ns : unit -> int64
(** time in ns which should be impervious to system time changes *)

val now_float_s : unit -> float
(** as [now_int64_ns] but in seconds *)

val sleep_at_least : ?stop_flag:bool Atomic.t -> float -> unit
(** [sleep_at_least stop_flag interval] sleeps for [interval] seconds, in
    subdivisions of 0.05 seconds or less. If provided, for each interval,
    [stop_flag] is consulted, and if true, an early return is triggered. *)
