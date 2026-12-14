#!/usr/bin/env bash
# Anvil demo: deploy the gate, sources, registries and verifiers; start 0xbow's mock ASP (unmodified) publishing into
# the local registry; approve labels, check root parity, attest membership and exclusion, revoke, re-check.
# Usage: scripts/demo-anvil.sh [anvil-port] [mock-asp-port]   (defaults 31717, 31718). Receipt gas is an ESTIMATE.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
port=${1:-31717}
asp_port=${2:-31718}
rpc=http://127.0.0.1:$port
export SKIP_DOTENV=1
for p in "$port" "$asp_port"; do
  if ss -ltn | grep -q ":$p "; then echo "demo: port $p is in use" >&2; exit 1; fi
done
mkdir -p "$here/runs"
# anvil's public development mnemonic; the keys live only in this process's environment.
mnemonic="test test test test test test test test test test test junk"
key() { cast wallet private-key --mnemonic "$mnemonic" --mnemonic-index "$1"; }
postman_key=$(key 0)
export DEMO_ADMIN_KEY=$(key 1) DEMO_V1_POSTMAN_KEY=$(key 2)
postman=$(cast wallet address --private-key "$postman_key")

anvil --port "$port" --chain-id 31337 --silent &
anvil_pid=$!
asp_pid=
cleanup() {
  [ -n "$asp_pid" ] && kill "$asp_pid" 2>/dev/null || true
  kill "$anvil_pid" 2>/dev/null || true
  wait 2>/dev/null || true
}
trap cleanup EXIT
echo "demo: anvil pid $anvil_pid on $rpc"
for _ in $(seq 50); do cast chain-id --rpc-url "$rpc" >/dev/null 2>&1 && break; sleep 0.2; done

node "$here/js/demo.mjs" deploy --rpc "$rpc" --postman "$postman"
registry=$(node -e 'console.log(require(process.argv[1]).v2Registry)' "$here/runs/demo-addresses.json")

cd "$here/vendor/privacy-pools-v2/packages/mock-asp"
RPC_URL=$rpc CHAIN_ID=31337 ASP_REGISTRY_ADDRESS=$registry POSTMAN_PRIVATE_KEY=$postman_key FORK_MODE=0 \
  MOCK_ASP_PORT=$asp_port ./node_modules/.bin/tsx src/cli/evm.ts > "$here/runs/mock-asp.log" 2>&1 &
asp_pid=$!
echo "demo: mock ASP pid $asp_pid on http://127.0.0.1:$asp_port"
for _ in $(seq 100); do curl -fs "http://127.0.0.1:$asp_port/health" >/dev/null 2>&1 && break; sleep 0.2; done
curl -fs "http://127.0.0.1:$asp_port/health" >/dev/null || { echo "demo: mock ASP did not start" >&2; cat "$here/runs/mock-asp.log" >&2; exit 1; }

cd "$here"
node "$here/js/demo.mjs" run --rpc "$rpc" --asp "http://127.0.0.1:$asp_port"
