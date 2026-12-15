# Runtime events tools

A collection of observability tools around the [runtime events tracing](https://ocaml.org/manual/runtime-tracing.html) system introduced in OCaml 5.0. Due to bugs present in OCaml 5.0, the minimum OCaml version supported by this package is OCaml 5.1.

To install runtime_events_tools:

```
opam install runtime_events_tools
```

The main tool is called `olly`, it provides a number of sub-commands for gathering runtime events and reporting. Run `olly --help` to see all available options.

### Reporting Garbage Collection Statistics

Running `olly gc-stats` will report the GC running time and GC tail latency profile of an OCaml executable.

| Metric                 | Description                                                                        |
|------------------------|------------------------------------------------------------------------------------|
| Wall time              | Real execution time of the program                                                 |
| CPU time               | Total CPU time across all domains                                                  |
| GC time                | Total time spent by the program performing garbage collection (major and minor)    |
| GC overhead            | Percentage of CPU time spent in GC                                                 |
| Max RSS                | Max observed RSS over the run of the program                                       |
| High watermark RSS     | OS reported max RSS peak over the run of the program (if available)                |
| Per domain time        | Table of per domain id timings stats (Wall, GC)                                    |
| GC latency profile     | Mean, standard deviation and percentile latency profile of GC events.              |
| Total heap             | Total amount of words allocated in both minor and major heaps                      |
| Minor heap             | Total amount of words allocated in minor heaps                                     |
| Major heap             | Total amount of words allocated in the major heap (including promoted words)       |
| Promoted words         | Total amount of words promoted from minor heaps to the major heap                  |
| Per domain allocations | Table of per domain id allocation stats (Total, Minor, Major, Promoted)            |
| Minor Gen, Major Gen   | Number of minor / major GC collections                                             |
| Compactions            | Number of GC compactions                                                           |
| Stats reliable         | May be false in case of imperfect event collection                                 |

Notes:
- All times are wall-clock and so include time spent blocking.
- Max RSS excludes the runtime events ring buffer footprint if the platform allows.
- Max RSS is obtained via regular polls (use `--proc-stat-freq` to tweak), and thus may miss RSS peaks and be an underestimate.
- At the time of writing this README, major heap words are underreported by the runtime (OCaml 5.3 to 5.5 at least) so Major heap can come out below Promoted words, and Total heap computation (`minor_heap - promoted_words + major_heap`) can underestimate.

```bash
$ olly gc-stats -- EXECUTABLE [ARGS]...
Execution times:
Wall time (s):  0.52
CPU time (s):   1.43
GC time (s):    0.73
GC overhead (% of CPU time):    50.88%
Max RSS (kB):   58896
High watermark RSS (kB):        61400

Per domain time:
Domain   Wall   GC(s)   GC(%)
0        0.52   0.29    54.56
1        0.44   0.21    47.60
2        0.47   0.23    49.86

GC latency profile:
#[Mean (ms):    0.27,    Stddev (ms):   0.59]
#[Min (ms):     0.00,    max (ms):      4.08]

Percentile       Latency (ms)
25.0000          0.00
50.0000          0.00
60.0000          0.01
70.0000          0.07
75.0000          0.15
80.0000          0.31
85.0000          0.65
90.0000          1.11
95.0000          1.56
96.0000          1.78
97.0000          2.03
98.0000          2.45
99.0000          2.79
99.9000          3.19
99.9900          4.08
99.9990          4.08
99.9999          4.08
100.0000         4.08

GC allocations (in words):
Total heap:      293644385
Minor heap:      301008700
Major heap:      40680938
Promoted words:  48045253 (15.96%)

Per domain allocations:
Domain   Total      Minor       Promoted   Major      Promoted(%)
0        99567436   101778306   18112446   15901576   17.80
1        97506200   99615197    15183210   13074213   15.24
2        96570749   99615197    14749597   11705149   14.81

Minor Gen: 475 collections
Major Gen: 34 collections 0 forced collections
Compactions: 0
Stats reliable: true
```

Note: if the GC pauses for longer than the histogram's highest bucket can record, the output will include a line of the form
#[Beyond histogram (> 17179869 ms): 5 events, mean (ms): 19000000, max (ms): 20000000]
In this case, mean and standard deviation results only apply to the histogram contents and do not include the outlier values. The max result does.

### Tracing a program

`olly trace` will record the runtime trace log in
[Fuchsia trace format](https://fuchsia.dev/fuchsia-src/reference/tracing/trace-format)
or
[Chrome tracing format](https://docs.google.com/document/d/1CvAClvFfyA5R-PhYUmn5OOQtYMH4h6I0nSsKchNAySU/preview)
. The trace format can be specified with the `--format` option, with the default being Fuchsia trace format.

Passing `--emit-counters` additionally records the runtime's counter events,
such as major heap occupancy and GC pacing. Every counter defined by the OCaml
runtime in use is emitted, so the set varies by OCaml version; see the
[runtime tracing](https://ocaml.org/manual/runtime-tracing.html) documentation
and the [`Runtime_events`](https://ocaml.org/manual/latest/api/Runtime_events.html)
API reference for what each one measures.

```bash
$ olly trace --format=fuchsia menhir_sysver.trace -- menhir -v --table sysver.mly # Fuchsia trace format
<snip>
$ ls menhir_sysver.trace
menhir_sysver.trace

$ olly trace --format=json menhir_sysver.trace -- menhir -v --table sysver.mly # Chrome tracing format
<snip>
$ ls menhir_sysver.trace
menhir_sysver.trace
```

Traces in either formats can be viewed in [perfetto trace viewer](https://ui.perfetto.dev/). Chrome format trace can also be viewed in `chrome://tracing` in chromium-based browsers.

![image](https://user-images.githubusercontent.com/410484/175475118-b08cbf06-a939-4edb-9336-20dfd464bb1b.png)

## Missed events

If olly does not read a domain's ring buffer fast enough then some events will be lost, which is reported as `Lost 1584944 ring buffer words, stats not reliable` at the end of the run, `Stats reliable` is `false`, and the JSON output contains `event_words_lost`. If this occurs the results from olly *may* be inaccurate. There are several ways to fix this:

1. Use `--freq` option to make olly read the ring buffer more frequently.
2. Increase the size of the ring buffer (set `OCAMLRUNPARAM=e=N` in `--attach` mode or use `--log-wsize` option in exec mode).

## Dependencies & Building olly from source

The library depends on [`hdr_histogram_ocaml`](https://github.com/ocaml-multicore/hdr_histogram_ocaml).

Note that `olly` must be built against the same OCaml runtime as the monitored process.
Otherwise, `olly` risks decoding event types differently than the process being monitored, and thus reporting erroneous results and statistics.