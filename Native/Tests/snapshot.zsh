#!/bin/zsh
# Stored-data fixtures and the behaviour snapshot (docs/modular-monolith-plan.md, phase 0).
# Usage: Tests/snapshot.zsh [--record] [--dump DIR]
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p .build
clang -dynamiclib -o .build/libfixed_clock.dylib Tests/Snapshot/fixed_clock.c
swift build --quiet --product SnapshotTests
bin=$(swift build --product SnapshotTests --show-bin-path)
# Fixed wall clock, fixed hash seed (Set and Dictionary order) and a fixed time zone.
HAFI_FIXED_TIME=1773309600 SWIFT_DETERMINISTIC_HASHING=1 TZ=Africa/Bujumbura \
  DYLD_INSERT_LIBRARIES="$PWD/.build/libfixed_clock.dylib" "$bin/SnapshotTests" "$@"
