# association-set-interop

One association-set format and one proof-of-membership interface that work across Privacy Pools association-set
provider (ASP) roots and a Howl-format pool. A Howl-format note carries a Privacy Pools deposit label in its rule slot
(a proposed placement: a POLICY rule with a label carry mode, spec section 7 and docs/CARRY-OVER.md section 2) and
proves, in Noir, that the label sits in a v1 or v2 ASP root: 36,515 UltraHonk gates and 721,330 gas through the gate
(MEASURED). It can also prove its leaf is absent from an exclusion list published in Howl's own tree family; that
proof speaks for the one leaf it names, and a spend-embedded check is the next milestone (docs/CARRY-OVER.md section
6). Both statements go through one Solidity gate with an adapter per root source. On a local anvil chain, 0xbow's own
mock ASP (MIT, run unmodified) publishes the v2 root, and the root it writes equals the root this repo's format
computes for the same labels. The v1 `Entrypoint` root for the same labels is computed by this repo's `js/asf.mjs` and
posted by the demo's postman account.

**Status: experimental, research code for local chains.** Format, circuits, gate, adapters, anvil demo and the
carry-over design note are in place; a viewing-tier spec and a label-subject exclusion circuit are the next
milestones.

## Run it

Needs Foundry 1.3.2 (forge, anvil, cast), Node with npm and pnpm 10.27 (tested with Node 25 and 22), yarn 1.22,
nargo 1.0.0 and bb 5.3.0 (paths via `NARGO` and `BB`, defaults `~/.nargo-versions/1.0.0/bin/nargo` and
`~/.bb-versions/5.3.0/bb`), `ss` and `curl`. About 2 GB of disk, nearly all upstream `node_modules`.

```bash
bash scripts/setup.sh        # fetch pinned upstreams, install, compile circuits, generate verifiers
bash scripts/test.sh         # 28 circuit tests, parity checks, 6 proofs, 20 contract tests with gas lines
bash scripts/demo-anvil.sh   # anvil on 31717 + 0xbow's mock ASP on 31718: approve, attest, revoke, exclude
```

[REPRODUCE.md](REPRODUCE.md) lists what each step prints.

## Headline numbers

| What | Result | Tag |
|---|---:|---|
| gates, one ASP membership check alone, Privacy Pools tree family (`pp_member`) | 31,404 | MEASURED (`bb gates`, UltraHonk) |
| gates, the same check in Howl's tree family (`howl_member`) | 2,857 | MEASURED |
| gates, Howl-format note: label in a v1 or v2 ASP root (`howl_pp_member`) | 36,515 | MEASURED |
| gates, Howl-format note: leaf absent from an exclusion list (`howl_exclusion`) | 9,074 | MEASURED |
| verify gas, optimized ZK UltraHonk verifier, by circuit, verifier account cold | 630,053 to 702,554 | MEASURED (forge, execution gas) |
| gas through the gate (source check, state-root check, verify) | 721,330 (v2 source), 721,796 (v1 Entrypoint), 681,283 (exclusion) | MEASURED (forge) |
| attest transaction on anvil | about 907,400 to 912,700 (ASP label), about 853,200 to 853,500 (exclusion) | ESTIMATE (anvil receipts, 8 runs; varies with proof bytes) |
| proof size | 7,232 to 8,768 B | MEASURED |
| mock ASP root vs this repo's root for the same 8 labels | equal | MEASURED (anvil demo) |
| checks | 28 of 28 circuit tests, 20 of 20 contract tests, 15 of 15 planted faults caught | MEASURED |

The Privacy Pools family hashes with circomlib Poseidon, which Noir computes in constraints; Howl's family uses the
Poseidon2 permutation that UltraHonk provides as a native gadget. That hash difference is the likely source of the
factor of about 11 between the two isolated checks (ratio DERIVED: 31,404 / 2,857 = 10.99; attribution INFERRED).

## What is here

- [spec/ASF-1.md](spec/ASF-1.md): set descriptor, the two tree families, leaf rules, sorted exclusion lists, the
  statements and their public inputs, root sources and acceptance, canonical snapshots, the label-in-rule-slot
  placement.
- [docs/CARRY-OVER.md](docs/CARRY-OVER.md): what happens to the association set when notes migrate from Privacy
  Pools v1 into a Howl-format pool; four carry options with their costs and what each keeps.
- [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md): Privacy Pools v1, v2, Railgun PPOI and the Howl-format exclusion
  list, what is built, what is specified and what is open.
- `circuits/`: Noir library `asf` and four statements. `contracts/src/`: `AssociationSetGate`, root source
  adapters, `LocalAspRegistry` (v2 call shape, for the mock ASP), `ExclusionRootRegistry`, a state-root fixture.
- `js/`: reference implementation (`asf.mjs`), parity checks, fixture prover, anvil demo driver.

Details and logs: [RESULTS.md](RESULTS.md). Sources: [SOURCES.md](SOURCES.md).

## Builds on

- Privacy Pools by 0xbow: `privacy-pools-core` (Apache-2.0) for the v1 Entrypoint, and `privacy-pools-v2-monorepo`
  `packages/mock-asp` and `packages/core-sdk` (MIT) for the mock ASP, both fetched at pinned commits and run
  unmodified.
- The Howl note format by hisoka-io (`hisoka-io/darkpool`, Apache-2.0): sponge, tree, note leaf and rule hash
  ported with their known-answer literals.
- noir-lang/poseidon (Apache-2.0), zk-kit LeanIMT, poseidon-lite, @zkpassport/poseidon2, viem (MIT).
- [`privacy-pools-migration-kit`](https://github.com/hisoka-io/privacy-pools-migration-kit) at commit 6e1847a, a Privacy Pools v1 to Howl-format migration lab by the
  same authors: its time-limited migration statement moves the deposit label into the new note.

Wording: "association set" and "proof of innocence" are the names the projects themselves use. Nothing here is a
statement about the legal standing of any set or proof.

## Licence

MIT OR Apache-2.0, at your option ([LICENSE](LICENSE)), except the parts ported from Apache-2.0 work, which stay
Apache-2.0: the Howl port (`circuits/asf/src/howl.nr` and the Howl functions and literals in `js/asf.mjs` and
`js/parity.mjs`) and the parts taken from `privacy-pools-migration-kit` (`circuits/asf/src/pp.nr`,
`scripts/fetch-ppc.sh`). Ported code keeps its notice in [NOTICE](NOTICE).
