#!/usr/bin/env bash
# Compile the four circuits, count their UltraHonk gates and generate their Solidity verifiers (ZK evm target,
# --optimized). Toolchain: nargo 1.0.0 and bb 5.3.0 by path (NARGO and BB override).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
NARGO=${NARGO:-$HOME/.nargo-versions/1.0.0/bin/nargo}
BB=${BB:-$HOME/.bb-versions/5.3.0/bb}
export SKIP_DOTENV=1
"$NARGO" --version | head -1
"$BB" --version
cd "$here/circuits"
"$NARGO" compile --workspace
# Nargo pins git dependencies by tag only; refuse to continue if the fetched poseidon tag is not the reviewed commit.
POSEIDON_COMMIT=e105cdd5c79c222860d53c5dfdb8fa8012b291c0
got=$(git -C "$HOME/nargo/github.com/noir-lang/poseidon/v0.4.0" rev-parse HEAD)
if [ "$got" != "$POSEIDON_COMMIT" ]; then
  echo "poseidon v0.4.0 resolves to $got, expected $POSEIDON_COMMIT; refusing to build" >&2
  exit 1
fi
echo "poseidon v0.4.0 at $got"
gen="$here/contracts/src/generated"
mkdir -p "$gen"
for c in pp_member howl_member howl_pp_member howl_exclusion; do
  mkdir -p "target/$c-vk"
  "$BB" write_vk -b "target/$c.json" -o "target/$c-vk" -t evm
  name=$(echo "$c" | sed -E 's/(^|_)([a-z])/\U\2/g')
  "$BB" write_solidity_verifier -k "target/$c-vk/vk" -o "$gen/${name}Verifier.sol" -t evm --optimized
  sed -i "s/contract HonkVerifier/contract ${name}Verifier/" "$gen/${name}Verifier.sol"
  echo "gates $c: $("$BB" gates -b "target/$c.json" -t evm 2>/dev/null | tr -d '\n ')"
done
sha256sum target/*-vk/vk
