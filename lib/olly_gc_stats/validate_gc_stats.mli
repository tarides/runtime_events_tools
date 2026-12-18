val validate_gc_stats : bool -> string list -> unit
(** [validate_gc_stats jsonlines files] validates each GC stats JSON file in
    [files], reading them as JSON Lines if [jsonlines] is set. Prints a result
    per file and exits with an error code if any file fails validation. *)
