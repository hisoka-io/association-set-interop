#!/usr/bin/env bash
# One-time setup: fetch privacy-pools-core (v1 Entrypoint, forge-std, OpenZeppelin) and 0xbow's mock ASP at pinned
# commits, install the JavaScript dependencies, compile the circuits and generate their verifiers.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
export SKIP_DOTENV=1
bash "$here/scripts/fetch-ppc.sh"
bash "$here/scripts/fetch-mock-asp.sh"
(cd "$here/js" && npm ci --ignore-scripts --no-audit --no-fund)
bash "$here/scripts/build-circuits.sh"
