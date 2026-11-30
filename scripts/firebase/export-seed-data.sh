#!/bin/bash
# Regenerates firebase/seed-data.json from the app's MockData.
# Run from the repo root after changing sample stores, menus, accounts or orders.
set -euo pipefail
cd "$(dirname "$0")/../.."
out_dir="$(mktemp -d)"
trap 'rm -rf "$out_dir"' EXIT
xcrun swiftc -O -o "$out_dir/export-seed" \
  DeliveryApp/Core/Models/*.swift \
  DeliveryApp/Core/Mock/MockData.swift \
  scripts/firebase/ExportSeed/main.swift
"$out_dir/export-seed" > firebase/seed-data.json
echo "Wrote firebase/seed-data.json"
