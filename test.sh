#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .cache
run_swift() {
  local target="$1"
  shift
  swiftc -module-cache-path .cache "$@" -o ".cache/$target"
  env -i PATH=/usr/bin:/bin HOME="$HOME" ".cache/$target"
}
run_swift watcher Sources/LocalWatch.swift Tests/LocalWatch/main.swift
run_swift motion Sources/Motion.swift Tests/main.swift
run_swift queue Sources/WindowFocus.swift Sources/Target.swift Tests/Queue/main.swift
run_swift bubble Sources/Bubble.swift Tests/Bubble/main.swift
run_swift pet Sources/{Pet,Motion,Accents,Frames}.swift Tests/Pet/main.swift
swiftc -module-cache-path .cache Sources/WindowFocus.swift Tests/Focus/Probe.swift -o .cache/focus-probe
node Tests/Focus/check.js .cache/focus-probe
node Tests/check.js
node Tests/sync.js
