# Reproduce

From a fresh clone, in this order. Every script sets `SKIP_DOTENV=1`; the fetch scripts refuse a checkout that
carries an `.env` file.

## 1. `bash scripts/setup.sh`

- `scripts/fetch-ppc.sh`: privacy-pools-core at `df4bf730214bf9d0c717a9258f7a74861758c269` into
  `vendor/privacy-pools-core`, `yarn install --frozen-lockfile --ignore-scripts`. Set `PPC_DIR` to an existing clone
  at that commit with `node_modules` to reuse it read only.
- `scripts/fetch-mock-asp.sh`: privacy-pools-v2-monorepo at `61fac03acd1fc306164ddc234f7fac4147d04493`, sparse
  (`packages/mock-asp`, `packages/core-sdk`, workspace files), checks the sha256 of five source files, then
  `pnpm install --frozen-lockfile --ignore-scripts --filter '@privacy-pools-v2/mock-asp...'` and builds core-sdk.
  Set `PPV2_URL` to a local clone that holds the commit to avoid the network fetch. About 4 to 5 minutes.
- `npm ci` in `js/`.
- `scripts/build-circuits.sh`: checks that nargo's fetched `noir-lang/poseidon` tag `v0.4.0` is commit
  `e105cdd5c79c222860d53c5dfdb8fa8012b291c0` and stops otherwise (nargo pins git dependencies by tag only), then
  prints a `gates <circuit>: {... "circuit_size": N}` line per circuit (expect
  31404, 2857, 36515, 9074) and the sha256 of each verifying key (RESULTS.md section 1).

## 2. `bash scripts/test.sh`

Prints, in order:
- `nargo test`: 12 + 4 + 3 + 6 + 3 tests passed (asf, howl_exclusion, howl_member, howl_pp_member, pp_member);
- `parity: all checks passed`, after 820 PP-family paths (each recomputed from leaf, index and siblings and compared
  with `@zk-kit/lean-imt` 2.2.4 `generateProof` and `verifyProof`) and 300 Howl-family paths;
- one line per proof with its size (8384, 7232, 8768, 8768, 8000, 8000 bytes; the last is the exclusion proof made
  under the forge attester's `contextFor` context);
- forge: 20 passed, with `verify gas <name> <gas> <proof bytes>` and `gate gas <name> <gas>` lines (RESULTS.md
  section 3).

## 3. `bash scripts/demo-anvil.sh [anvil-port] [mock-asp-port]`

Defaults 31717 and 31718; the script refuses ports already in use, starts anvil and 0xbow's mock ASP, and stops both
on exit. Prints deploy addresses and gas, then 8 steps ending in `demo: 8 steps, all checks passed`; the run record
is `runs/demo.json` and the mock ASP's log is `runs/mock-asp.log`. Receipt gas on anvil is an estimate.

## 4. Planted-fault check

RESULTS.md section 5 lists the 15 planted faults. To repeat one, edit the line it names, run `scripts/test.sh`, see
the named test fail, then `git checkout` the file and run `scripts/test.sh` again to see it pass.
