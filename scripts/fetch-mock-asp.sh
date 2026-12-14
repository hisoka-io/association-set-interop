#!/usr/bin/env bash
# Fetch 0xbow's mock ASP (packages/mock-asp, MIT) and the core-sdk it builds on (packages/core-sdk, MIT) from
# privacy-pools-v2-monorepo at a pinned commit, sparse, install their dependencies with pnpm and build core-sdk.
# Nothing from it is copied into this repo. PPV2_URL may name a local clone that holds the commit.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
PPV2_COMMIT=61fac03acd1fc306164ddc234f7fac4147d04493
PPV2_URL=${PPV2_URL:-https://github.com/0xbow-io/privacy-pools-v2-monorepo}
dest=$here/vendor/privacy-pools-v2
export SKIP_DOTENV=1
if [ ! -d "$dest/.git" ]; then
  mkdir -p "$dest"
  git -C "$dest" init -q
  git -C "$dest" remote add origin "$PPV2_URL"
  git -C "$dest" config core.sparseCheckout true
  # Only the files the demo runs; the upstream root .npmrc and every .env file stay out of the checkout.
  printf '%s\n' /package.json /pnpm-lock.yaml /pnpm-workspace.yaml /packages/mock-asp/ /packages/core-sdk/ \
    /packages/circuits/package.json '!.env*' '!.npmrc' > "$dest/.git/info/sparse-checkout"
fi
git -C "$dest" fetch -q --depth 1 --filter=blob:none origin "$PPV2_COMMIT"
git -C "$dest" checkout -q --detach "$PPV2_COMMIT"
[ "$(git -C "$dest" rev-parse HEAD)" = "$PPV2_COMMIT" ] || { echo "fetch-mock-asp: wrong commit" >&2; exit 1; }
if find "$dest" -maxdepth 4 \( -name '.env*' -o -name '.npmrc' \) -not -path '*/node_modules/*' | grep -q .; then
  echo "fetch-mock-asp: checkout carries an .env or .npmrc file; refusing to continue" >&2; exit 1; fi
sha() { sha256sum "$dest/$1" | cut -d' ' -f1; }
check() { [ "$(sha "$1")" = "$2" ] || { echo "fetch-mock-asp: sha256 mismatch on $1" >&2; exit 1; }; }
check packages/mock-asp/src/core/AspState.ts 7c7cf0e0ca626354349350a8ae7486ba2e6ea31f81f821a730f56eee09f8abdf
check packages/mock-asp/src/core/MockAspHttpServer.ts ef90eefa9c7fcf59f570ab83f6726421e5cbf2fc8a074c34157babe30ed931ca
check packages/mock-asp/src/evm/EvmAspRootPublisher.ts cd3e2ffe35dc2e9bf4d5be63ef40f96d85952ec90862bda3f208e35a70c48493
check packages/core-sdk/src/services/MerkleService.ts b0abab1282452ab396f5eac373106f286c7ec2dd797a156036c2045977edc6ec
check packages/core-sdk/src/services/PoseidonHashService.ts 7cb39e6665b7987a7a6c4ea9e3c9616240c543b398002f49965934f10bcf7f49
(cd "$dest" && pnpm install --frozen-lockfile --ignore-scripts --filter '@privacy-pools-v2/mock-asp...' )
(cd "$dest/packages/core-sdk" && pnpm exec tsup >/dev/null)
echo "fetch-mock-asp: privacy-pools-v2 $PPV2_COMMIT ready in $dest"
