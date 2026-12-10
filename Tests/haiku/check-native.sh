#!/bin/sh
# Standalone queue and native bridge checks; artifacts stay in this checkout.
set -eu

test_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo_dir=$(CDPATH= cd -- "$test_dir/../.." && pwd)
mkdir -p "$test_dir/obj"
build_dir=$(mktemp -d "$test_dir/obj/native-check.XXXXXX")
trap 'rm -rf "$build_dir"' 0
trap 'exit 1' 1 2 15
# gnustep-make may include flags in CXX (for example clang++ -std=c++11).
set -f
set -- ${CXX:-c++}

"$@" -std=c++11 -Wall -Wextra -Werror -pthread \
  -I"$repo_dir/Headers" "$test_dir/event-queue.cpp" \
  -o "$build_dir/event-queue"
"$build_dir/event-queue"
echo "Haiku event queue: PASS"

if [ "$(uname -s)" != Haiku ]; then
  echo "Haiku native bridge: SKIP (requires Haiku and app_server)"
  exit 0
fi

"$@" -std=c++11 -pthread -I"$repo_dir/Headers" \
  -I"$repo_dir/Source/haiku" "$test_dir/native-bridge.cpp" \
  "$repo_dir/Source/haiku/HaikuBridge.cpp" -lbe \
  -o "$build_dir/native-bridge"
"$build_dir/native-bridge"
echo "Haiku native bridge: PASS"
