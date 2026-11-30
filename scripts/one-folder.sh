#!/bin/bash
# Moves Holocron from a student folder plus a separate planner folder to one folder.
# Report only unless you add --apply. See scripts/one-folder/main.swift for every step.
#
#   scripts/one-folder.sh                      # report what it would do
#   scripts/one-folder.sh --apply              # do it, in the student folder
#   scripts/one-folder.sh --to ~/Somewhere/Holocron --apply   # copy everything to a new folder and do it there

set -euo pipefail
cd "$(dirname "$0")/.."

OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

swiftc -O -o "$OUT/one-folder" \
  Holocron/Core/CSV.swift \
  Holocron/Core/Schema.swift \
  scripts/one-folder/main.swift
"$OUT/one-folder" "$@"
