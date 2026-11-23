open Cmdliner

let positive_or_zero_float =
  let parse s =
    let f = Arg.Conv.parser Arg.float s in
    Result.bind f (fun f ->
        if f >= 0. then Ok f
        else Error (Printf.sprintf "%g is not a positive or zero value" f))
  in
  Arg.Conv.of_conv ~parser:parse Arg.float

let help_secs =
  [
    `S Manpage.s_common_options;
    `P "These options are common to all commands.";
    `S "MORE HELP";
    `P "Use $(mname) $(i,COMMAND) --help for help on a single command.";
    `Noblank;
    `S Manpage.s_bugs;
    `P
      "Check bug reports at \
       http://github.com/tarides/runtime_events_tools/issues.";
  ]

let sdocs = Manpage.s_common_options

let freq_option =
  let doc =
    "Set the interval that olly sleeps in seconds, after performing a \
     [Runtime_events.read_poll]. Fractions of seconds are supported. A value \
     of 0.0 will skip sleeping altogether."
  in
  Arg.(
    value
    & opt positive_or_zero_float 0.01 (* Poll at 100Hz by default. *)
    & info [ "freq" ] ~docv:"freq" ~doc)

let ring_wait_timeout_option =
  let doc =
    "Set the total time, in seconds, that olly waits for the ring file to \
     appear, before failing (on some OSs like macOS, the first exxecution of a \
     binary can be slow). Fractions of seconds are supported. This value must \
     be greater or equal to the value of $(b,--ring-wait-interval). Defaults \
     to 5s."
  in
  Arg.(
    value
    & opt positive_or_zero_float 5. (* 5s by default. *)
    & info [ "ring-wait-timeout" ] ~docv:"ring-wait-timeout" ~doc)

let ring_wait_interval_option =
  let doc =
    "Set the slice interval that olly sleeps in seconds, while waiting for the \
     ring file to appear. Fractions of seconds are supported. A value of 0.0 \
     will skip sleeping altogether. This value must be less or equal to that \
     of $(b,--ring-wait-timeout). Defaults to 5ms."
  in
  Arg.(
    value
    & opt positive_or_zero_float 0.005 (* 5ms by default. *)
    & info [ "ring-wait-interval" ] ~docv:"ring-wait-interval" ~doc)

let proc_stat_freq_option =
  let doc =
    "Set the interval, in seconds, at which the process status and the peak \
     RSS of the monitored process are sampled. Sampling runs on a dedicated \
     domain, independently of $(b,--freq). The value must be positive. The \
     peak is the maximum RSS over samples, less the resident pages of the \
     runtime events ring buffer where they can be attributed to it (currently \
     on Linux, OSX, Windows and FreeBSD). A shorter interval lowers the chance \
     of missing a transient peak, at the cost of more sampling overhead."
  in
  Arg.(
    value
    & opt positive_or_zero_float 0.1 (* Sample at 10Hz by default. *)
    & info [ "proc-stat-freq" ] ~docv:"proc-stat-freq" ~doc)

let runtime_events_dir =
  let doc =
    "Sets the directory where the .events files containing the runtime event \
     tracing system’s ring buffers will be located. If not specified a \
     temporary directory will be used."
  in
  Arg.(value & opt (some string) None & info [ "d"; "dir" ] ~docv:"dir" ~doc)

let runtime_events_log_wsize =
  let doc =
    "Size of the per-domain runtime events ring buffers in log powers of two \
     words. Defaults to 16."
  in
  Arg.(
    value & opt (some int) None & info [ "log-wsize" ] ~docv:"log-wsize" ~doc)

let exec_args p =
  let exec_and_args, ea_docv =
    let doc =
      Printf.sprintf
        "Executable and arguments to trace. NB the executable must be compiled \
         against the same OCaml version as $(b,olly) (here, %s). Prepend -- to \
         protect arguments that start with a dash."
        Sys.ocaml_version
    in
    let docv = "EXECUTABLE" in
    (Arg.(value & pos_right (p - 1) string [] & info [] ~docv ~doc), docv)
  in
  let attach_opt, ao_docv =
    let doc =
      "Attach to the process with the given PID. The directory containing the \
       PID.events file may be specified. This option cannot be combined with \
       EXECUTABLE."
    in
    let docv = "[directory:]pid" in
    let parser str =
      let exception Fail of string in
      try
        let dir, pid_str =
          match String.rindex_opt str ':' with
          | None -> (".", str)
          | Some idx ->
              ( String.sub str 0 idx,
                String.sub str (idx + 1) (String.length str - idx - 1) )
        in
        let pid =
          try int_of_string pid_str
          with _ ->
            raise (Fail (Printf.sprintf "expected integer pid, got %s" pid_str))
        in
        if not @@ Sys.file_exists dir then
          raise (Fail (Printf.sprintf "directory %s does not exist" dir));
        if not @@ Sys.is_directory dir then
          raise (Fail (Printf.sprintf "file %s is not a directory" dir));
        Ok (dir, pid)
      with Fail msg -> Error msg
    in
    let printer fmt (dir, pid) =
      match dir with
      | "." -> Format.fprintf fmt "%d" pid
      | _ -> Format.fprintf fmt "%s:%d" dir pid
    in
    let dir_and_pid_conv = Arg.conv' ~docv (parser, printer) in
    ( Arg.(
        value
        & opt (some dir_and_pid_conv) None
        & info [ "a"; "attach" ] ~docv ~doc),
      docv )
  in
  let cat_docvs sep = Printf.sprintf "%s %s --attach=%s" ea_docv sep ao_docv in
  let combine dir_and_pid args =
    match (args, dir_and_pid) with
    | [], Some (dir, pid) -> Ok (Launch.Attach (dir, pid))
    | _ :: _, None -> Ok (Launch.Execute args)
    | [], None ->
        Error (Printf.sprintf "required %s is missing" (cat_docvs "or"))
    | _ ->
        Error (Printf.sprintf "more than one of %s specified" (cat_docvs "and"))
  in
  Term.(term_result' ~usage:true (const combine $ attach_opt $ exec_and_args))

let main name commands =
  let main_cmd =
    let doc = "An observability tool for OCaml programs" in
    let info = Cmd.info name ~doc ~sdocs in
    Cmd.group info commands
  in

  exit (Cmd.eval main_cmd)
