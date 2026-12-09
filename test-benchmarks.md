| Command | Last Run | Recommended Timeout |
| --- | --- | --- |
| `lua5.1 tests/ledger.lua` | 0.03 s | 30 s |
| `tools/build.sh` | 1.01 s | 30 s |
| `python3 tools/assets.py` | 0.65 s | 30 s |
| `tests/game/run.sh` | 145 s | 290 s |
| `PZ_TEST_VIEWPOINT=1 tests/game/run.sh` | 46.72 s | 94 s |
| `PZ_TEST_BUILD_BUY=1 tests/game/run.sh` | 85 s | 170 s |

The drive crafting preview benchmark used two isolated game launches with the same recipe set, 20,000 non-recipe rows and 128 distinct serialized screw stacks. Times cover the first recipe index through publication of the disk preview, including the native UI refresh.

| Preview implementation | Elapsed | Ticks | Preview tick p95 | Longest preview tick |
| --- | ---: | ---: | ---: | ---: |
| Fixed work per tick (5f6a7d9) | 23.34 s | 438 | 2 ms | 19 ms |
| Time-budgeted scan | 6.50 s | 119 | 3 ms | 25 ms |

With the same fixture, the two-open test measures wall time from opening the drive's crafting window until a disk-backed recipe becomes craftable. It closes and immediately reopens the unchanged drive before starting a craft.

| Implementation | First open | Second open |
| --- | ---: | ---: |
| Before (a3b52cc) | 4,207 ms | 1,309 ms |
| Cached disk scan and 16 ms opening budget | 929 ms | 63 ms |
