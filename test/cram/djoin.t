Test for GC time during Domain.join:
  $ export OCAML_RUNTIME_EVENTS_PRESERVE=1
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
  $ olly gc-stats --dir . --json -o test.json ../run_domain_gc.exe
  $ zstd <$(ls -1 *.events) >events.gz
  $ ../test_gc_no_outliers.exe test.json || { base64 events.gz; exit 1; }
  $ rm -f *.events
