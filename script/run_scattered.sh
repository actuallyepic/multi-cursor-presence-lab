#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
./build_and_run.sh --scatter "$@"
