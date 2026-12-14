# Results

Toolchain: nargo 1.0.0 (Noir `poseidon` dependency tag v0.4.0, checked at commit e105cdd5), bb 5.3.0 (UltraHonk, `-t
evm`, ZK, `--optimized` Solidity verifier), forge and anvil 1.3.2, solc 0.8.28 (cancun, optimizer 10,000 runs), Node
25. Machine: 16 cores, shared with other jobs. Runs: the working tree and fresh clones of the repo following README;
every MEASURED figure below matched across them unless a range is given.

## 1. Circuit size

Command: `bash scripts/build-circuits.sh` (prints `bb gates -t evm`).

| circuit | statement | ACIR opcodes | UltraHonk gates | public inputs | tag |
|---|---|---:|---:|---:|---|
| `pp_member` | label in a Privacy Pools ASP root (v1 or v2 leaf rule), plus a Poseidon binding | 11,085 | 31,404 | 4 | MEASURED |
| `howl_member` | subject in a Howl-family allow set, plus a Poseidon2 binding | 421 | 2,857 | 3 | MEASURED |
| `howl_pp_member` | Howl note under a Howl state root, its rule slot opens to the label, label in a PP ASP root, binding | 11,179 | 36,515 | 5 | MEASURED |
| `howl_exclusion` | Howl note under a Howl state root, leaf absent from a sorted exclusion list, binding | 989 | 9,074 | 4 | MEASURED |

All trees are depth 32. DERIVED: the PP-family isolated check is 31,404 / 2,857 = 10.99 times the Howl-family one;
adding the Howl note opening, the Howl state path and the rule slot to the PP check costs 36,515 - 31,404 = 5,111
gates.

Verifying keys (sha256 of `target/<circuit>-vk/vk`, identical in the working tree and a fresh clone): `pp_member`
7f8f210c...191a1, `howl_member` 77b32046...ae138, `howl_pp_member` ec2de2a4...7805, `howl_exclusion` b6315e55...cb57.

## 2. Proofs

Command: `node js/fixtures.mjs` (inside `scripts/test.sh`).

| circuit | proof bytes | prove time, 16 threads | tag |
|---|---:|---:|---|
| `pp_member` | 8,384 | 0.46 to 3.15 s | MEASURED |
| `howl_member` | 7,232 | 0.23 to 0.97 s | MEASURED |
| `howl_pp_member` | 8,768 | 0.50 to 2.62 s | MEASURED |
| `howl_exclusion` | 8,000 | 0.30 to 1.81 s | MEASURED |

Prove times are wall-clock `bb prove` on a machine running other jobs. The range spans 9 runs of
`node js/fixtures.mjs`, directly or inside `scripts/test.sh` (4 in the working tree, 5 from fresh clones of the
repo following README); it tracks machine load and is an observed spread, not a bound.

## 3. Gas

Command: `cd contracts && forge test -vv` (inside `scripts/test.sh`). Execution gas measured with `gasleft()` around
the call from the test contract. Every verifier and the gate are deployed in `setUp` and each direct verify runs in
its own test, so every row pays the cold account access of the contract it calls.

| call | gas | tag |
|---|---:|---|
| `PpMemberVerifier.verify` | 684,250 | MEASURED |
| `HowlMemberVerifier.verify` | 630,053 | MEASURED |
| `HowlPpMemberVerifier.verify`, v2 proof | 702,554 | MEASURED |
| `HowlPpMemberVerifier.verify`, v1 proof | 702,554 | MEASURED |
| `HowlExclusionVerifier.verify` | 666,268 | MEASURED |
| `AssociationSetGate.verifyMembership`, v2 source (`LocalAspRegistry`) | 721,330 | MEASURED |
| `AssociationSetGate.verifyMembership`, v1 source (privacy-pools-core `Entrypoint` behind its proxy) | 721,796 | MEASURED |
| `AssociationSetGate.verifyMembership`, exclusion source | 681,283 | MEASURED |
| gate overhead over a direct verify, v2 label | 721,330 - 702,554 = 18,776 | DERIVED |
| gate overhead over a direct verify, exclusion | 681,283 - 666,268 = 15,015 | DERIVED |

Verify gas moves by 15 to 37 gas between test bodies that differ in memory layout around the call; each figure is
for its test as written and repeats across fresh proofs.

Anvil demo (8 runs of `scripts/demo-anvil.sh`: 3 in the working tree, 5 from fresh clones), transaction receipts,
ESTIMATE. The `attest` receipt depends on the bytes of each fresh ZK proof (calldata cost), so it moves by a few
hundred gas between runs. The figures are the spread of the 8 runs and describe what was observed; another run can
land a little outside them:

| transaction | receipt gas |
|---|---:|
| `attest`, Howl note label against the mock ASP's v2 root | 907,448 to 907,688 |
| `attest`, Howl note label against the v1 Entrypoint root | 912,402 to 912,606 |
| `attest`, Howl note leaf against the exclusion root | 853,208 to 853,448 |
| `updateASPRoot` sent by the mock ASP, first / later | 68,816 / 51,704 to 51,716 |
| `Entrypoint.updateRoot` (v1) | 167,061 |
| deploy `HowlPpMemberVerifier` / `HowlExclusionVerifier` / `AssociationSetGate` | 3,755,054 / 3,664,265 / 979,593 |

`attest` includes 21,000 base, calldata for an 8 kB proof and the storage write of the binding record.

## 4. Interop checks on anvil

All MEASURED, in each of the 8 demo runs:
1. 0xbow's mock ASP approved 8 labels through its admin API and published each root to `LocalAspRegistry`. The
   leaves it serves equal `Poseidon(label)` for the 8 labels, and the registry root it wrote
   (20182109361806983887721389578222232940858933106540781721328523649917177284653) equals the root
   `js/asf.mjs` computes under the ASF-1 `pp-v2` descriptor.
2. The v1 Entrypoint (privacy-pools-core, deployed behind its proxy) received the `pp-v1` root of the same labels,
   computed by `js/asf.mjs` and posted by the demo's postman account (the mock ASP publishes the v2 root only).
3. A Howl-format note carrying label 3 (v2 rule) attested through `PrivacyPoolsV2AspSource`; a note carrying label 4
   (v1 rule) attested through `PrivacyPoolsV1AspSource`.
4. The mock ASP revoked label 3. Replaying the earlier proof reverted with `SetRootNotAccepted`, and label 3's leaf
   is no longer served, so no new proof can be built.
5. An exclusion list of 7 values was published with its snapshot sha256; a note not on the list attested; the
   witness builder refused a note on the list.

## 5. Tests and planted faults

- Circuits: 28 of 28 Noir tests pass (`nargo test --workspace`: asf 12, howl_exclusion 4, howl_member 3,
  howl_pp_member 6, pp_member 3), including Howl known-answer literals for the tree, the note core and leaf, and two
  rule hashes, and circomlib Poseidon literals. Negative tests cover each statement's state-root (where it has one),
  set-root and binding constraints. MEASURED (`nargo test --workspace`).
- JavaScript: Howl literals and the circomlib literal match. PP-family Lean IMT: 820 of 820 paths (every index of
  every size 1 to 40) recompute the `@zk-kit/lean-imt` 2.2.4 root from (leaf, index, siblings), their non-zero
  siblings equal zk-kit's `generateProof` siblings, and zk-kit's `verifyProof` accepts. Howl family: 300 of 300 paths
  (sizes 1 to 24) recompute the root, and a right child at an empty level is refused. MEASURED (`node js/parity.mjs`).
- Contracts: 20 of 20 forge tests pass, 11 of them fail-closed cases (stale ASP root, stale exclusion root, empty
  v1 Entrypoint, v1 proof under a v2 set, unknown state root, tampered proof, other context, `attest` from a caller
  other than the one the proof was made for, out-of-field input, unknown set, registry and registration rules), and
  one test that `attest` accepts the intended caller and records the set root. MEASURED (`forge test`).
- Planted faults, 15 of 15 caught, each restored byte-identical by sha256 and green again. MEASURED.
  - Circuits and gate: rule-slot check removed (2 circuit tests red, among them the one where a prover switches the
    leaf rule), indexed-list upper bound removed, tree level dropped from the Howl node hash, gate source check
    removed, gate leaf rule taken from a constant, v1 adapter accepting any root, a Howl tag changed in JavaScript.
  - Parity, binding and build: every PP sibling set to 0 in `leanPath` (parity red), the path recompute ignoring the
    index bit (parity red), `attest` using `contextFor(address(0))` (`test_attest_bindsCaller` red), the
    `howl_exclusion` binding assert removed, the `howl_exclusion` state-root assert removed, the `pp_member` binding
    assert removed, the `howl_member` set-root assert removed (each: the matching negative test passes when it
    should fail), and a wrong expected poseidon commit (build refused).
  - The indexed-list upper-bound fault also turns `asf::indexed::member_value_is_refused` red for the right reason:
    its fixture uses a canonical index, so only the missing refusal makes it fail.

## 6. Scope

Built here: the common format (ASF-1), the proof-of-membership interface (gate plus three source adapters), a
working circuit and contract on anvil against 0xbow's mock ASP, gates and gas per membership proof for both tree
families, the set carry-over design note, and a compatibility matrix (3 of 4 publisher columns built; the Railgun
PPOI column follows once its list leaf and tree format is published). Next milestones: the viewing-tier spec, the
label-subject exclusion circuit, and a membership check embedded in a spend statement.
