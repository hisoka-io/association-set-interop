#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Fetch privacy-pools-core (Apache-2.0) at a pinned commit and install its JavaScript dependencies, for the v1
# Entrypoint, OpenZeppelin and forge-std that the contract tests compile against. Nothing from it is copied into
# this repo. PPC_DIR may point at an existing clone at the same commit with node_modules installed; it is then used
# read only.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
PPC_COMMIT=df4bf730214bf9d0c717a9258f7a74861758c269
dest=${PPC_DIR:-$here/vendor/privacy-pools-core}
mkdir -p "$here/vendor"
if [ -n "${PPC_DIR:-}" ]; then
  [ "$(git -C "$dest" rev-parse HEAD)" = "$PPC_COMMIT" ] || { echo "fetch-ppc: $dest is not at $PPC_COMMIT" >&2; exit 1; }
  [ -d "$dest/node_modules/forge-std" ] || { echo "fetch-ppc: $dest has no node_modules" >&2; exit 1; }
else
  if [ ! -d "$dest/.git" ]; then
    mkdir -p "$dest"
    git -C "$dest" init -q
    git -C "$dest" remote add origin https://github.com/0xbow-io/privacy-pools-core
  fi
  git -C "$dest" fetch -q --depth 1 origin "$PPC_COMMIT"
  git -C "$dest" checkout -q --detach "$PPC_COMMIT"
  [ "$(git -C "$dest" rev-parse HEAD)" = "$PPC_COMMIT" ] || { echo "fetch-ppc: wrong commit" >&2; exit 1; }
  # Upstream tracks two .env.example templates; remove them by name, unread, so no tool ever loads one.
  rm -f "$dest/packages/contracts/.env.example" "$dest/packages/sdk/.env.example"
  if find "$dest" -maxdepth 4 -name '.env*' -not -path '*/node_modules/*' | grep -q .; then
    echo "fetch-ppc: upstream tree carries an .env file; refusing to continue" >&2; exit 1; fi
  (cd "$dest" && SKIP_DOTENV=1 yarn install --frozen-lockfile --ignore-scripts --network-timeout 600000)
fi
ln -sfn "$dest/node_modules/@zk-kit/lean-imt.sol" "$here/vendor/lean-imt-sol"
[ "$dest" = "$here/vendor/privacy-pools-core" ] || ln -sfn "$dest" "$here/vendor/privacy-pools-core"
echo "fetch-ppc: privacy-pools-core $PPC_COMMIT ready in $dest"
