// Builds a deterministic scenario (ASP label sets, a Howl-format state tree, an exclusion list), proves the four
// circuits on it and writes runs/fixtures/<name>.json for the forge tests. Usage: node js/fixtures.mjs
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { encodeAbiParameters, keccak256, toHex } from 'viem';
import {
  bindingHowl, bindingHowlSubject, bindingPp, exclusionWitness, leanPath, LEAF_RULE_PP_V1, LEAF_RULE_PP_V2,
  noteLeaf, policyLabelRule, ppSetLeaf, prove, R, ROOT,
} from './asf.mjs';

export const field = (s) => BigInt(keccak256(toHex(s))) % R;
export const CONTEXT = field('association-set-interop.fixture.context');
// AssociationSetGate.contextFor(ATTESTER) for the gate contracts/test/Gate.t.sol places at GATE_AT on chain 31337.
export const GATE_AT = '0x6a7e000000000000000000000000000000006a7e';
export const ATTESTER = '0x0000000000000000000000000000000000a77e57';
export const ATTEST_CONTEXT = BigInt(keccak256(encodeAbiParameters(
  [{ type: 'uint256' }, { type: 'address' }, { type: 'address' }], [31337n, GATE_AT, ATTESTER]))) % R;

// Eight deposit labels, shaped like v1 labels (keccak256 output reduced mod r).
export const LABELS = Array.from({ length: 8 }, (_, i) => field(`label-${i}`));

export function note(i, conditions) {
  return {
    note_version: 1n,
    asset_id: 0x11234567890123456789012345678901234567890n,
    note_type: 0n,
    conditions_hash: conditions,
    value: 1000n + BigInt(i),
    owner: field(`owner-${i}`),
    psi: field(`psi-${i}`),
    parents: 0n,
    c_mint_x: field('c-mint-x'),
  };
}

// State tree of 12 notes: note 3 carries LABELS[3] for a v2 ASP, note 4 carries LABELS[4] for a v1 ASP.
export function scenario() {
  const notes = Array.from({ length: 12 }, (_, i) => {
    if (i === 3) return note(i, policyLabelRule(LABELS[3], LEAF_RULE_PP_V2));
    if (i === 4) return note(i, policyLabelRule(LABELS[4], LEAF_RULE_PP_V1));
    return note(i, 0n);
  });
  const leaves = notes.map(noteLeaf);
  // Exclusion list: the leaves of notes 0, 2, 7 and 9 plus three values outside the tree.
  const excluded = [leaves[0], leaves[2], leaves[7], leaves[9], field('x-1'), field('x-2'), field('x-3')];
  return { notes, leaves, excluded };
}

function ppInputs(leafRule, aspIndex) {
  const aspLeaves = LABELS.map((l) => ppSetLeaf(leafRule, l));
  const asp = leanPath('pp', aspLeaves, aspIndex);
  return { asp };
}

function main() {
  const out = join(ROOT, 'runs', 'fixtures');
  mkdirSync(out, { recursive: true });
  const { notes, leaves, excluded } = scenario();
  const results = [];
  const save = (name, pkg, inputs, extra) => {
    const r = prove(pkg, inputs);
    const body = { circuit: pkg, proof: '0x' + r.proof.toString('hex'), publics: r.publics.map((x) => x.toString()),
      proofBytes: r.proof.length, proveMs: Math.round(r.proveMs), ...extra };
    writeFileSync(join(out, `${name}.json`), JSON.stringify(body, null, 1) + '\n');
    results.push(`${name}: circuit ${pkg}, proof ${r.proof.length} B, ${r.publics.length} public inputs, prove ${Math.round(r.proveMs)} ms`);
  };

  // pp_member against a v2 ASP set, label 5.
  {
    const { asp } = ppInputs(LEAF_RULE_PP_V2, 5);
    const salt = field('salt-pp');
    save('pp_member_v2', 'pp_member', {
      set_root: asp.root, leaf_rule: LEAF_RULE_PP_V2, context: CONTEXT, binding: bindingPp(LABELS[5], salt, CONTEXT),
      label: LABELS[5], salt, index: asp.index, siblings: asp.siblings,
    }, { setRoot: asp.root.toString() });
  }
  // howl_member: the same eight values as an allow set in the Howl family.
  {
    const set = leanPath('howl', LABELS, 5);
    const salt = field('salt-howl');
    save('howl_member', 'howl_member', {
      set_root: set.root, context: CONTEXT, binding: bindingHowlSubject(LABELS[5], salt, CONTEXT),
      subject: LABELS[5], salt, index: set.index, siblings: set.siblings,
    }, { setRoot: set.root.toString() });
  }
  // howl_pp_member: note 3 (v2 label) and note 4 (v1 label).
  for (const [i, rule, name] of [[3, LEAF_RULE_PP_V2, 'howl_pp_member_v2'], [4, LEAF_RULE_PP_V1, 'howl_pp_member_v1']]) {
    const state = leanPath('howl', leaves, i);
    const { asp } = ppInputs(rule, i);
    save(name, 'howl_pp_member', {
      state_root: state.root, asp_root: asp.root, leaf_rule: rule, context: CONTEXT,
      binding: bindingHowl(notes[i].psi, CONTEXT), note: notes[i], label: LABELS[i], leaf_index: state.index,
      state_siblings: state.siblings, asp_index: asp.index, asp_siblings: asp.siblings,
    }, { stateRoot: state.root.toString(), setRoot: asp.root.toString() });
  }
  // howl_exclusion: note 5 is not on the list; once under CONTEXT, once under the forge attester's gate context.
  {
    const i = 5;
    const state = leanPath('howl', leaves, i);
    const ex = exclusionWitness(excluded, leaves[i]);
    for (const [name, context] of [['howl_exclusion', CONTEXT], ['howl_exclusion_attest', ATTEST_CONTEXT]]) {
      save(name, 'howl_exclusion', {
        state_root: state.root, deny_root: ex.root, context, binding: bindingHowl(notes[i].psi, context),
        note: notes[i], leaf_index: state.index, state_siblings: state.siblings, low_value: ex.low.value,
        low_next: ex.low.next, low_index: ex.index, deny_siblings: ex.siblings,
      }, { stateRoot: state.root.toString(), setRoot: ex.root.toString() });
    }
    let refused = false;
    try { exclusionWitness(excluded, leaves[2]); } catch { refused = true; }
    results.push(`exclusion witness for a listed leaf (note 2) refused by the builder: ${refused}`);
  }
  writeFileSync(join(out, 'context.txt'), CONTEXT.toString() + '\n');
  console.log(results.join('\n'));
}

if (import.meta.url === `file://${process.argv[1]}`) main();
