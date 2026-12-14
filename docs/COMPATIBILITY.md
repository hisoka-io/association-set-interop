# Compatibility matrix

Status of each pairing between a set publisher and a Howl-format note, as of the pinned commits below. "Built" means
a circuit and contract in this repo verify it on a local chain; "spec" means ASF-1 describes it and a circuit is the
next milestone; "read" means the facts come from the cited source only.

Sources (read 2026-12-14): privacy-pools-core at df4bf730 (Apache-2.0; circuits GPL-3.0 via circomlib, read only);
privacy-pools-v2-monorepo at 61fac03a (mock-asp and core-sdk MIT, contracts BUSL-1.1 and circuits GPL-3.0, both read
only); Railgun's private proofs of innocence documentation,
https://docs.railgun.org/wiki/assurance/private-proofs-of-innocence (the PPOI circuits repository grants no licence
and was not opened); Howl at b17ae056 (Apache-2.0).

## Set publishers

| | Privacy Pools v1 ASP | Privacy Pools v2 ASP | Railgun PPOI lists | Howl-format exclusion list (this repo) |
|---|---|---|---|---|
| polarity | allow | allow | allow (a commitment's proof of innocence per list) | deny |
| subject | deposit label | deposit label | blinded commitment (READ: docs) | note leaf |
| leaf | `label` | `Poseidon(label)` | not documented in the docs read | `P2_tag(value, next)` sorted |
| tree | zk-kit LeanIMT, circomlib Poseidon | same | not documented in the docs read | Lean IMT, Poseidon2 with level |
| root on chain | `Entrypoint.updateRoot(uint256,string)`, `latestRoot()` | `ASPRegistry.updateASPRoot(uint256,bytes)`, `latestASPRoot()` | per-list roots held by PPOI nodes (READ: docs) | `ExclusionRootRegistry.publish(uint256,bytes32)` |
| accepted roots | latest only (`PrivacyPool.withdraw`) | latest only (`PoolVault`) | not checked here | latest only |
| ASF-1 descriptor | `pp-leanimt-poseidon` / `pp-v1` | `pp-leanimt-poseidon` / `pp-v2` | open | `howl-leanimt-poseidon2` / `howl-indexed` |

## Howl-format note against each publisher

| publisher | statement | status | gates (UltraHonk, MEASURED) | verify gas (forge, MEASURED) |
|---|---|---|---|---|
| Privacy Pools v1 ASP | label in the note's rule slot is in the v1 root | built: `howl_pp_member`, `PrivacyPoolsV1AspSource` against a deployed v1 `Entrypoint` | 36,515 | 702,554 direct; 721,796 through the gate |
| Privacy Pools v2 ASP | label in the note's rule slot is in the v2 root | built: same circuit with `leaf_rule = 2`, `PrivacyPoolsV2AspSource`; root published by 0xbow's mock ASP on anvil | 36,515 | 702,554 direct; 721,330 through the gate |
| Howl-format exclusion list | note leaf absent | built: `howl_exclusion`, `ExclusionRootRegistry` | 9,074 | 666,268 direct; 681,283 through the gate |
| Howl-format exclusion list over labels | label in the rule slot absent | spec (docs/CARRY-OVER.md section 6) | next milestone | next milestone |
| Railgun PPOI | a Howl note's origin in a PPOI list | open: needs the list's leaf and tree format, which the public docs read here do not state, and the circuits grant no licence to reuse | n/a (open) | n/a (open) |

## What each pairing needs, by column

- **Privacy Pools v1 and v2**: built as shown above. A label must reach the note through a checked path (a migration
  statement that moves the label into the note) because a v1 leaf is the raw label (spec section 3.3).
- **Railgun PPOI**: a published byte-level description of the list leaves and tree; with it the PPOI column becomes
  one more ASF-1 descriptor and one more leaf rule.
- **Howl**: the rule slot holds labels in a Howl-format pool that has a rule circuit for the POLICY label rule with
  the label carry mode (docs/CARRY-OVER.md section 2), a candidate placement; at b17ae056 Howl's plain circuits
  refuse any non-zero rule (Howl `docs/design/kernel.md` section 6, rule 1).
