#!/usr/bin/env bash
# Circuit tests, JavaScript parity checks, proof fixtures, then the contract tests with their gas lines.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
NARGO=${NARGO:-$HOME/.nargo-versions/1.0.0/bin/nargo}
export SKIP_DOTENV=1
export FOUNDRY_ALLOW_PATHS="[$(realpath "$here/vendor/privacy-pools-core"),$(realpath "$here/vendor/lean-imt-sol")]"
(cd "$here/circuits" && "$NARGO" test --workspace --silence-warnings)
node "$here/js/parity.mjs"
mkdir -p "$here/runs"
node "$here/js/fixtures.mjs"
(cd "$here/contracts" && forge test -vv)
