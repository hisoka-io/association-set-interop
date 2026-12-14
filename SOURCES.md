# Sources

Read 2026-12-13 to 2026-12-14. "Reused" means code or literals in this repo come from it (see NOTICE); "run" means
fetched and executed unmodified; "read" means ideas or facts only.

| Source | Licence | Use |
|---|---|---|
| 0xbow-io/privacy-pools-core, https://github.com/0xbow-io/privacy-pools-core, commit df4bf730 | Apache-2.0 (circuits and generated verifiers GPL-3.0 via circomlib) | run: v1 `Entrypoint` deployed in tests and demo; read: `PrivacyPool.withdraw` latest-root rule, `Entrypoint.updateRoot`/`latestRoot`, `circuits/merkleTree.circom` Lean IMT semantics. Nothing copied from the circuits |
| 0xbow-io/privacy-pools-v2-monorepo, https://github.com/0xbow-io/privacy-pools-v2-monorepo, commit 61fac03a | mock-asp and core-sdk MIT; contracts BUSL-1.1; circuits GPL-3.0-or-later | run: `packages/mock-asp` (HTTP server, admin API, EVM publisher) on anvil; read: `AspState.leafForLabel` (leaf = Poseidon(label)), core-sdk `MerkleService` (@zk-kit/lean-imt 2.2.4, empty root 0), `ASPRegistry.updateASPRoot`/`latestASPRoot` call shape and checks, `PoolVault` latest-root rule, `Transact.circom` label hashing and depth 18. Nothing copied from the BUSL or GPL files |
| hisoka-io/darkpool (Howl), commit b17ae056 | Apache-2.0 | reused: sponge, Lean IMT, note core and leaf, rule hash, three tags and their test literals (`packages/circuits/shared/src/`); read: `docs/design/kernel.md` (rule kinds, POLICY carry "kept", plain circuits refuse rules) |
| noir-lang/poseidon v0.4.0 (tag at commit e105cdd5c79c222860d53c5dfdb8fa8012b291c0, checked by `scripts/build-circuits.sh`), https://github.com/noir-lang/poseidon | Apache-2.0 | dependency: circomlib-compatible Poseidon in Noir |
| zk-kit LeanIMT (`@zk-kit/lean-imt` 2.2.4), https://github.com/privacy-scaling-explorations/zk-kit | MIT | dependency: parity reference for the PP tree family |
| poseidon-lite 0.3.0 | MIT | dependency: circomlib Poseidon in JavaScript |
| @zkpassport/poseidon2 0.6.2 | MIT | dependency: Poseidon2 permutation in JavaScript, checked against Howl's literals |
| viem 2.22.14 | MIT | dependency: chain client |
| `privacy-pools-migration-kit`, https://github.com/hisoka-io/privacy-pools-migration-kit, commit 6e1847a, a Privacy Pools v1 to Howl-format migration lab by the same authors; its time-limited migration statement moves the deposit label into the new note | Apache-2.0 | reused (kept Apache-2.0, see NOTICE item 7): the PP Lean IMT gadget shape in `circuits/asf/src/pp.nr` and the fetch, checkout and `.env` refusal steps of `scripts/fetch-ppc.sh`; read 2026-12-14: the migration statement and its association-set carry-over section |
| Railgun private proofs of innocence docs, https://docs.railgun.org/wiki/assurance/private-proofs-of-innocence | docs | read: list providers, blinded commitments, per-list roots |
| Railgun-Privacy/circuits-ppoi | no licence granted | not opened; noted as the reason the PPOI column stays open |
| Railgun-Community/private-proof-of-innocence | MIT | read 2026-12-13: node and list-provider roles |
| EthSystems shielded-pool-compliance PoC, https://github.com/ethsystems/pocs | Apache-2.0 | read 2026-12-13: a policy-inside-the-pool design, compared in the compatibility discussion |
| intelena/association-set, https://github.com/intelena/association-set | MIT | read 2026-12-13: snapshot and root-registry ideas |
| ePrint 2026/3256 (OpenAC+), https://ia.cr/2026/3256 | CC BY | read 2026-12-13: registry membership and non-membership in one statement |
| ethresear.ch t/23624, "Tracing bad funds through shielded pools" | forum | read 2026-12-13: an alternative key-holder tracing model |
| EIP-8182 | CC0 | read 2026-12-13: an enshrined pool that defines no policy |
| ethereum/ERCs and EIPs search | n/a | no standard for an association-set root registry or ASP wire format found (INFERRED from search) |
