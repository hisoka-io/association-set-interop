# ASF-1: a common association-set format and proof-of-membership interface

Version 1, draft. Status: research specification with a working reference (circuits/, contracts/, js/).

ASF-1 describes an association set (an allow list or an exclusion list of field elements published as a Merkle root)
so that one wallet, one circuit library and one on-chain entry point can work with sets published by different
providers: Privacy Pools v1 and v2 association-set providers (ASPs) and a Howl-format pool's exclusion list. It does
not define who is in a set or why. It defines bytes, hashes, roots and statements.

## 1. Terms

- **Set**: an ordered list of leaves, each a BN254 scalar field element (below r =
  21888242871839275222246405745257275088548364400416034343698204186575808495617).
- **Subject**: the value a set speaks about. Privacy Pools sets speak about deposit labels; the Howl exclusion list
  speaks about note leaf commitments.
- **Polarity**: `allow` (a proof shows the subject is in the set) or `deny` (a proof shows it is absent).
- **Family**: the tree hash and node rule a set's root is built with.
- **Leaf rule**: the map from subject to stored leaf.
- **Source**: the contract a root is read from, with its acceptance rule.

## 2. Set descriptor

Every set is named by a descriptor. JSON, keys in this order:

```json
{
  "asf": 1,
  "family": "pp-leanimt-poseidon",
  "leafRule": "pp-v2",
  "polarity": "allow",
  "subject": "label",
  "maxDepth": 32,
  "source": { "chainId": 31337, "address": "0x...", "abi": "pp-v2-asp-registry", "accept": "latest" }
}
```

| field | values |
|---|---|
| `family` | `pp-leanimt-poseidon`, `howl-leanimt-poseidon2` (section 3) |
| `leafRule` | `pp-v1`, `pp-v2`, `identity`, `howl-indexed` (section 3) |
| `polarity` | `allow`, `deny` |
| `subject` | `label`, `note-leaf` |
| `maxDepth` | 32 in this reference. A lean root does not depend on the maximum depth, so a depth-32 gadget also verifies roots of sets built for smaller maxima (Privacy Pools v2 uses 18) as long as the set holds at most 2^32 leaves |
| `source.abi` | `pp-v1-entrypoint` (`latestRoot()`), `pp-v2-asp-registry` (`latestASPRoot()`), `asf-exclusion-registry` (`latestRoot()`, `isAcceptedRoot(uint256)`) |
| `source.accept` | `latest`: only the newest published root. Every source in this reference uses `latest` (section 5.3) |

## 3. Families and leaf rules

### 3.1 `pp-leanimt-poseidon`
zk-kit LeanIMT. `parent = Poseidon(left, right)` with circomlib's BN254 Poseidon (t = 3). A node with no right
sibling passes up unhashed. Root of one leaf is the leaf; the empty set has no root, and registries and the
v2 core-sdk use 0 for it, which no source accepts. This is the tree of privacy-pools-core `circuits/merkleTree.circom`
and of v2's `@zk-kit/lean-imt` 2.2.4 `MerkleService`.

### 3.2 `howl-leanimt-poseidon2`
Lean IMT with the level bound into every node: `parent = P2([left, right, level])` where `P2` is the Poseidon2
(t = 4, rate 3) sponge with capacity word `3 * 2^64` and no tag. A node with no right sibling passes up unhashed; a
proof refuses a right-child index bit at a level with a zero sibling, so every leaf has one index. This is Howl's
state tree (`packages/circuits/shared/src/lib.nr` at b17ae056).

### 3.3 Leaf rules

| rule | leaf | family | used by |
|---|---|---|---|
| `pp-v1` | `label` | pp | Privacy Pools v1 ASP root |
| `pp-v2` | `Poseidon(label)` (circomlib, t = 2) | pp | Privacy Pools v2 ASP root (`AspState.leafForLabel`) |
| `identity` | the subject | howl | allow sets of values that are already domain-separated hashes |
| `howl-indexed` | `P2_tag([value, next])`, tag `0x0912eb89aa6f2c6b` | howl | exclusion lists (section 4) |

Tags are the top 8 bytes of keccak256 of a label string, placed in the sponge's capacity word as
`len * 2^64 + tag`, as Howl does: `0xbf469b747693a6f6` = "association-set-interop.bind",
`0x0912eb89aa6f2c6b` = "association-set-interop.indexed.leaf".

**Leaf and node domain separation.** In a lean tree an internal node can be presented as a leaf with a shorter
path. `pp-v1` stores the raw label, so it is safe only because a v1 label is set by the pool contract
(keccak256 of scope and nonce, reduced mod r) and a prover cannot choose it. A Howl-format note that carries a label
(section 7) must receive that label from a path that checked it, never from the note owner's choice. `pp-v2`,
`howl-indexed` and Howl note leaves are hashes under their own domain and cannot equal a node of their tree except
by a hash collision.

## 4. Exclusion lists

A `deny` set is the ascending list of distinct subjects `v1 < v2 < ... < vn`, all in `[1, r)`, stored as the leaves
`(0, v1), (v1, v2), ..., (vn, 0)` in that order (a sentinel at 0, and `next = 0` meaning "no larger value"). The root
is rebuilt from the sorted list at each publication, so the root is a function of the set's contents alone and any
party can recompute it from the snapshot (section 6).

Non-membership of `x`: a leaf `(v, n)` is under the root, `v < x`, and `n = 0` or `x < n`. Both comparisons are full
254-bit field comparisons in the circuit (`Field::lt`).

## 5. Proof-of-membership interface

### 5.1 Statements
Each statement has the public inputs below, in this order. `context` is chosen by the consumer (section 5.2) and
`binding` is the value a consumer may record.

| statement | circuit | public inputs |
|---|---|---|
| label of a Howl-format note in a Privacy Pools ASP root | `howl_pp_member` | `state_root, asp_root, leaf_rule, context, binding` |
| leaf of a Howl-format note absent from an exclusion list | `howl_exclusion` | `state_root, deny_root, context, binding` |
| a label in a Privacy Pools ASP root, alone | `pp_member` | `set_root, leaf_rule, context, binding` |
| a subject in a Howl-family allow set, alone | `howl_member` | `set_root, context, binding` |

`binding` for the two note statements is `P2_BIND([psi, context])`, where `psi` is the note's own secret word. It is
unlinkable to the note for anyone who does not know `psi`. Parties who do know `psi` (the note owner, the payer
who created the note, and a compliance key holder that can derive the note's content key) can link it. Inside a
spend circuit the nullifier takes this role; the standalone statements exist for proofs given to a third party.

### 5.2 Context
A consumer fixes `context` so a proof cannot be replayed elsewhere. The reference gate's `attest` uses
`keccak256(abi.encode(chainId, gate, caller)) mod r`.

### 5.3 Root sources and acceptance
```solidity
interface IAssociationSetSource {
  function isAcceptedRoot(uint256 root) external view returns (bool);
}
```
Adapters: `PrivacyPoolsV1AspSource` (v1 `Entrypoint.latestRoot()`), `PrivacyPoolsV2AspSource` (`latestASPRoot()`),
`ExclusionRootRegistry` (its own latest root). Both Privacy Pools versions accept only the latest ASP root in their
own withdraw paths (v1 `PrivacyPool.withdraw`, v2 `PoolVault`), so the adapters do the same. An exclusion list must
also be checked against its latest root: an older root would let a subject listed since then pass. A root of 0, a
reverting source and a source with no root are all "not accepted".

Consequence for wallets: a proof made against an ASP root stops verifying when the provider publishes the next
root. Wallets prove late and retry on `SetRootNotAccepted`.

### 5.4 Gate
`AssociationSetGate.verifyMembership(setId, stateRoot, setRoot, context, binding, proof)` reverts unless: the set is
registered; every input is below r; the set's source accepts `setRoot`; the pool's known-root check accepts
`stateRoot`; the set's verifier accepts the proof with the public inputs of its statement, where `leaf_rule` comes
from the set's registration and never from the caller. A set's kind, leaf rule, source and verifier are fixed at
registration.

## 6. Canonical snapshot
`{"asf":1,"descriptor":{...},"leaves":["<decimal>", ...]}` serialised with no whitespace, keys in the order shown,
leaves in tree order (insertion order for `allow`, the section 4 order for `deny`). Its sha256 is the snapshot id.
The exclusion registry records it with each root; a Privacy Pools registry's content id field can carry a pointer to
it.

## 7. A Privacy Pools label inside a Howl-format note
A Howl note commits to a rule slot, `conditions_hash = H_RULE([kind, w0, ..., w7])`. ASF-1 places a label in a
POLICY rule (kind 6, carry "kept" in Howl's kernel table) with words
`[ASF_POLICY_LABEL = 1, label, leaf_rule, 0, 0, 0, 0, 0]`. The label is therefore part of the note's leaf, a spend
that keeps the rule keeps the label for every output to the same owner, and `leaf_rule` names which ASP flavour the
label was issued under. Kept alone drops the label on payment outputs; a label rule circuit needs the label carry
mode of docs/CARRY-OVER.md section 2 (copy the label to every output, payments included, and refuse to merge inputs
with different labels). At b17ae056 Howl's kind numbers are provisional and Howl's plain circuits refuse every
non-zero rule, so this placement is a candidate for a rule circuit, shown working here in a standalone statement.

## 8. What ASF-1 leaves to the consumer
Who may publish a root, how often, and with what policy; what an application does with a binding; how a label
reaches a note (the migration path in docs/CARRY-OVER.md is one answer). ASF-1 makes no statement about the legal
status of any set or proof.
