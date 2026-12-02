GC time per domain must not exceed its wall time when domain indices are reused
by successive domains (issue #35):
  $ olly gc-stats --json -o test.json ../run_domain_pool.exe 20
  $ ../test_gc_time_le_wall.exe test.json
