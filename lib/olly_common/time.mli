val now_int64_ns : unit -> int64
(** time in ns which should be impervious to system time changes *)

val now_float_s : unit -> float
(** as [now_int64_ns] but in seconds *)

val sleep :
  ?stop_check_interval:float -> ?stop_flag:bool Atomic.t -> float -> unit
(** [sleep ~stop_check_interval ~stop_flag duration] sleeps for [duration]
    seconds, in slices of [stop_check_interval] seconds (by default 0.05s). For
    each slice, [stop_flag] is consulted, and if true, an early return is
    triggered. *)

val poll_until_some :
  ?stop_check_interval:float ->
  ?stop_flag:bool Atomic.t ->
  float ->
  (unit -> 'a option) ->
  'a option
(** [poll_until_some ~stop_check_interval ~stop_flag interval f] calls [f ()]
    exactly once every [interval] seconds, sleeping in between calls if
    necessary, in slices of [stop_check_interval] seconds (by default 0.05s). If
    [f] takes longer than [interval] then no sleep occurs between calls.
    Iteration stops when [f ()] returns [Some _] (which is returned by
    [poll_while]) or [stop_flag] becomes [true] (where [None] is returned). *)

val poll_until :
  ?stop_check_interval:float ->
  ?stop_flag:bool Atomic.t ->
  float ->
  (unit -> bool) ->
  unit
(** As [poll_until_some], but iteration continues until [f ()] returns [true].
*)
