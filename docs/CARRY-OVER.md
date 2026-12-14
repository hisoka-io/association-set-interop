# Design note: carrying an association set across a pool migration

Setting: notes leave a Privacy Pools v1 pool and enter a new pool that uses the Howl note format, with a time-limited
migration statement that moves the deposit label into the new commitment. This note asks what happens to the
association set at that moment and after. Every gate count below is MEASURED by `bb gates` (UltraHonk, bb 5.3.0) on
this repo's circuits; see RESULTS.md.

## 1. What has to survive

1. **Membership.** A note whose deposit label is approved by the ASP before migration should still count as
   approved after it.
2. **Revocation.** An ASP removes a label when it learns something new about a deposit. A removal that happens
   after migration should still reach the migrated note, or retroactive screening ends at the migration.
3. **Privacy.** The label stays private through the move and in every later proof.
4. **Checkability.** Anyone should be able to check that the set the new pool reads is the set the provider
   published, without trusting whoever copied it.

## 2. Where the label lives after migration

The migration statement opens the old commitment `Poseidon(value, label, Poseidon(nullifier, secret))` and writes
the label into the new note. In the Howl format the natural slot is the rule slot: a POLICY rule with words
`[1, label, leaf_rule, 0, ...]` (spec/ASF-1.md section 7). The label is then committed in the leaf, hidden from
observers, and visible to whoever can open the note (owner, payer, compliance key holder), the same audience as the
value.

Carry inside the new pool: Howl's kernel table gives POLICY the carry rule "kept" (outputs to the same owner keep
the rule). A label rule needs more than that: Privacy Pools v2 gives every output one label and conserves value per
label, so a payment output carries the label too and a join of two different labels cannot yield one output. A rule
circuit for labels should therefore (a) copy the label to every output, including payments, and (b) refuse to merge
inputs with different labels into one output. This label carry mode differs from "kept" and is a candidate for
Howl's kernel table.

## 3. Four ways to carry the set

| option | what the new pool reads | membership after | revocation after | per-proof cost of the set check |
|---|---|---|---|---|
| A. read the old provider | the old ASP's latest root (v1 `Entrypoint.latestRoot()`) through `PrivacyPoolsV1AspSource` | yes | yes, while the provider keeps publishing for the old pool | PP family: `howl_pp_member` 36,515 gates in all, of which the ASP path is the PP-family Lean IMT |
| B. republish in the same family | a new registry the provider updates with the same label list and leaf rule | yes | yes | same as A |
| C. republish in the Howl family | a registry with leaves `P2_tag(label)` in the Howl tree family | yes | yes | Howl family: the isolated check is 2,857 gates against 31,404 for the PP family (`howl_member` vs `pp_member`) |
| D. freeze at the snapshot | the ASP root recorded at wind-down | yes | no: removals after the freeze never reach migrated notes | either family |

Option D needs no publisher after the freeze and is the one option that loses property 2, so it suits a pool that is
being wound down with no screening after it. Options A and B keep the provider's workflow unchanged; A needs nothing new
on chain, B lets the provider stop serving the old pool. Option C changes the leaf rule, so it needs a new circuit path
and a translation step (section 4), and in return each later proof's set check costs about a tenth of the gates
(DERIVED: 2,857 / 31,404 = 0.091 for the isolated circuits, which include their binding hash).

## 4. Checking a republished set

Every root in ASF-1 is a function of a canonical snapshot (spec section 6): the descriptor plus the leaf list. A
republished set (options B and C) is checkable when the publisher posts, with each new root, the snapshot of the
source set it was built from:

1. fetch the source snapshot; recompute the source root under the source descriptor; compare with the source
   registry's root at the stated block;
2. apply the target leaf rule to the same label list; recompute the target root; compare with the new registry.

Both steps are deterministic and run in `js/asf.mjs` (`leanPath`, `ppSetLeaf`, `snapshot`). No trust in the
translator is needed beyond availability: a wrong translation is visible to anyone who runs the two steps.

## 5. During the migration window

While notes are still moving, two roots are live: the old provider's (the migration statement checks the label
against it, as a v1 withdraw would) and the new pool's (later spends check against it). With option A they are the
same root. With B or C the new pool should accept a proof only against its own latest root, and the publisher
should publish the new root in the same block range as each old-root update, so a label approved in the old pool is
approved in the new one before its first spend there. A label removed in the old pool before migration cannot
migrate at all (the migration statement checks the live root) and leaves through ragequit, as in v1 at df4bf730.

## 6. Exclusion lists after migration

A Howl-format pool can also hold a deny list (section 4 of the spec). Two subjects are possible for migrated
notes:

- **note leaves** (the Howl-native design, `howl_exclusion`, 9,074 gates): the list names specific notes. A
  provider that revokes a label must find the notes that carry it, which only parties who can open notes can do.
  A listed note's owner can still spend it into a fresh leaf that is not on the list, so a leaf-subject list
  holds only when the exclusion check sits inside the spend statement itself (a stated next milestone); a
  standalone `howl_exclusion` proof speaks for that one leaf at that list root;
- **labels** (a deny list over the label in the rule slot): the list names labels, so a revocation in the old
  provider's terms translates one to one. The circuit is `howl_exclusion` with the subject taken from the rule
  slot instead of the leaf; building it is the next milestone for this repo.

An allow list over labels (options A to C) and a deny list over labels say the same thing with opposite polarity;
the deny form keeps the proof valid while the list does not grow, the allow form needs the provider to approve
every label first.

## 7. What leaks

- The set id a proof is checked against is public. A pool where only migrated notes prove against a Privacy Pools
  set marks each such spend as "from a migrated note"; the crowd for those spends is the migrated notes, not the
  whole pool. A pool can avoid this by having every spend prove against the same set (unlabelled notes would carry
  a label of their own deposit).
- The binding of a standalone proof is linkable by anyone who knows the note's `psi` (spec section 5.1).
- Proving against the latest root only means a proof made just before a root update fails and is retried; the
  retry timing is visible to the relayer.
