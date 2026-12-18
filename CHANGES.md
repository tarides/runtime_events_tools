### Unreleased
* Remove the deprecated `latency` command (@ngorogiannis)
* Drop support for OCaml 5.0, 5.1 and 5.2 (@ngorogiannis)

### 0.5.5
* Support building with OxCaml (#161, #187, @edwintorok)
* Label the two per-domain tables distinctly in the human-readable `gc-stats` output,
  and fix the README command lines (#185, @klakplok)
* Omit the meaningless `total_heap` field from `gc-stats` output on OCaml < 5.3 (#184, @klakplok)
* Plug the FXT trace library into `olly_bare`, which allowed bumping max supported domain 
  count to 4096, consistent with OCaml >=5.3 (#186, @klakplok)
* Replace the `trace` and `trace-fuchsia` dependencies with a custom FXT
  library focused on write performance. Fixed FXT and JSON trace trace discrepancies (#166, @tmcgilchrist, @klakplok)
* Fix per-domain GC overhead and inconsistent per-domain tables in `gc-stats`,
  and false failures in `validate-gc-stats` (#167, @klakplok)
* Expose `--ring-file-timeout` and `--ring-file-interval` options (#176, @ngorogiannis)
* Report the kernel-maintained high watermark RSS of the process on Linux / Windows only (#168, @ngorogiannis)
* Exclude the runtime events ring buffer from the max RSS reported by
  `gc-stats`, on Linux, macOS, Windows and FreeBSD. (#151, #152, #154, #158, @ngorogiannis)
* Don't tokenize positional arguments containing spaces (#160, @ngorogiannis)
* Deprecate the `latency` command, and document in `olly --help` that olly
  and the traced program must be built with the same OCaml compiler (#162, @ngorogiannis)
* Document what `--emit-counters` emits, linking to the runtime tracing manual
  and the `Runtime_events` API reference (#123, @tmcgilchrist)
* Handle `STW_HANDLER`/`EV_MINOR` events in `gc-stats` (#145, @edwintorok)
* Approximate missing ring start/stop events (#144, @edwintorok)
* Add `olly validate-gc-stats [FILE.json]...` to sanity check `gc-stats` JSON output (#143, @edwintorok)
* Emit valid JSON from `gc-stats` and `trace`, using Jsont (#140, #141, @edwintorok)
* Emit nanosecond precision timestamps in the JSON backend of `trace`   (#141, @edwintorok)
* Make the package installable on Windows, which requires OCaml >= 5.3 (#135, @ngorogiannis)
* Report lost words, not events (#126, @ngorogiannis)
* Count explicit GC calls made by any domain, not just the main one (#127, @ngorogiannis)
* Give each domain its own track in Fuchsia output (#130, @ngorogiannis)
* Propagate exit codes from child processes (#128, @edwintorok)
* Wait for the traced process to initialise its ring buffers (#109, @ngorogiannis)
* Report a failure to launch or attach as an error, and don't print empty statistics (#109, @ngorogiannis)
* Check process status from a dedicated domain (#100, @ngorogiannis)
* gc-stats no longer prints a (zeroed) stats block when the run fails; it now reports only the error (#100, @ngorogiannis)
* Add a `stats-reliable` field to the JSON output, recording whether events were lost (#106, @ngorogiannis)
* Add OCaml 5.5 implementation of `gc-stats` using word sized counters (#90, @tmcgilchrist)
* Sample max RSS usage from a dedicated domain (#96, @ngorogiannis)
* Record and don't crash on latencies above histogram threshold (#93, @ngorogiannis)
* Extract common code between gc stats implementations for OCaml 5.0 and 5.3 (#93, @ngorogiannis)
* Report peak RSS during `gc-stats` (#85, @udesou)
* Report more GC allocation statistics in `gc-stats` (#61, @tmcgilchrist)
* Keep the events file if `OCAML_RUNTIME_EVENTS_PRESERVE` is set, print the
  `gc-stats` captured so far on Ctrl-C, and fix `gc-stats --attach` (#88, @tmcgilchrist)

### 0.5.4
* Reinstate olly latency command. (#86, @tmcgilchrist)
* Avoid overriding the user's OCAMLRUNPARAM settings. (#83, @gasche)
* Remove help subcommand, as it relies on cmdliner internals. (#81, @theAlexes)
* Fix cmdliner 2.0 compatibility. (#80, @krfantasy)
* Log path when create_cursor raises an exception. (#66, @tmcgilchrist)
* Add option to specify runtime events dir and log size. (#66, @tmcgilchrist)

### 0.5.3
* Use trace instead of tracing (#57 #59, @patricoferris @tmcgilchrist)
* Add an option to control sleep interval between calls to read_poll (#60, @tomjridge @tmcgilchrist)

### 0.5.2

* Allow olly to attach to an external process (#45, @eutro)
* Fix executable arguments when launching a process. (#55, @tmcgilchrist)
* Emit runtime counter events for tracing (#46, @kayceesrk)
* Make counters optional. (#49, @kayceesrk)
* Fix GC stats to use timestamp from events (#48,  @kayceesrk)

### 0.5.1

* Fix support on ARM64 platforms (Linux and MacOS) (#34, @tmcgilchrist)
* Remove ocamlfind dependency. (#36, @tmcgilchrist)
* Expand gc-stats help (#28, @ju-sh)

### 0.5.0

* Custom events for json (#24, @Sudha247)
* Improvements to correct gc-stats (#19, @Sudha247)
* olly trace: ingest custom events starting from OCaml 5.1 (#17, @TheLortex)

### 0.4.0

* Fix dependencies (#14, @Sudha247)
* Improve JSON output produced by olly gc-stats (#13, @punchagan)
* Mention Fuchsia format in the README (#11, @Sudha247)
* Gc subcommand (#10, @Sudha247)
* Add Fuchsia Trace Format output to olly (#6, @tomjridge)
* Added --output option to redirect olly printing (#5, @ElectreAAS)
* Added json printing option (#4, @ElectreAAS)

### 0.3

* Initial opam release

### 0.2

* Initial opam release

### 0.1

* Initial opam release
