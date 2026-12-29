#!/usr/bin/env bash
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CMD="${1:-status}"
shift || true

case "$CMD" in
  up|status|diag|sync-wg|down)
    exec node "$LAB_DIR/orchestrator.js" "$CMD" "$@"
    ;;
  test)
    exec node "$LAB_DIR/test-multi-mikrotik.js" "$@"
    ;;
  *)
    echo "Usage: ./lab/lab.sh {up|status|test|sync-wg|down [--clean]}"
    exit 1
    ;;
esac
