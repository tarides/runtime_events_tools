val gc_stats :
  ring_wait_timeout:float ->
  ring_wait_interval:float ->
  process_poller_sleep:float ->
  poll_sleep:float ->
  json:bool ->
  output:string option ->
  runtime_events_dir:string option ->
  runtime_events_log_wsize:int option ->
  Olly_common.Launch.exec_config ->
  [> `Ok of unit | `Error of bool * string ]
(** [gc_stats ... exec_args] runs or attaches to the program described by
    [exec_args], collects GC statistics from its runtime events and prints a
    report to [output] (stderr if [None]), as JSON if [json] is set. Returns
    [`Error] if launching or consuming events fails. *)
