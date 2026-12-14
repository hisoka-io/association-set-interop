// ASF-1 reference library: the two tree families, leaf rules, the sorted exclusion list, the Howl note leaf and rule
// slot, and a prover that writes Prover.toml, runs nargo and bb, and returns proof bytes with public inputs.
// Spec: spec/ASF-1.md.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { permute } from '@zkpassport/poseidon2';
import { poseidon1, poseidon2 as circomPoseidon2, poseidon3 as circomPoseidon3 } from 'poseidon-lite';

export const R = 21888242871839275222246405745257275088548364400416034343698204186575808495617n;
export const MAX_DEPTH = 32;
export const LEAF_RULE_PP_V1 = 1n;
export const LEAF_RULE_PP_V2 = 2n;
export const ASF_POLICY_LABEL = 1n;
export const KIND_POLICY = 6n;
export const TAG = {
  CORE: 0xa9d4f7b128b7a98an,
  LEAF: 0x450c025ae6a1c343n,
  RULE: 0x615ec4df74acccddn,
  BIND: 0xbf469b747693a6f6n,
  INDEXED_LEAF: 0x0912eb89aa6f2c6bn,
};
const TWO_POW_64 = 1n << 64n;

export const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const CIRCUITS = join(ROOT, 'circuits');
const NARGO = process.env.NARGO ?? join(process.env.HOME, '.nargo-versions', '1.0.0', 'bin', 'nargo');
const BB = process.env.BB ?? join(process.env.HOME, '.bb-versions', '5.3.0', 'bb');

// Howl Poseidon2 sponge (t = 4, rate 3, IV = len * 2^64 + tag), as Howl's shared/src/sponge.nr.
export function howlHash(tag, input) {
  let state = [0n, 0n, 0n, BigInt(input.length) * TWO_POW_64 + tag];
  const full = Math.floor(input.length / 3);
  for (let c = 0; c < full; c++) {
    for (let i = 0; i < 3; i++) state[i] = (state[i] + input[c * 3 + i]) % R;
    state = permute(state);
  }
  const rem = input.length % 3;
  if (input.length === 0 || rem !== 0) {
    for (let j = 0; j < rem; j++) state[j] = (state[j] + input[full * 3 + j]) % R;
    state = permute(state);
  }
  return state[0];
}

export const FAMILY = {
  pp: (left, right) => circomPoseidon2([left, right]),
  howl: (left, right, level) => howlHash(0n, [left, right, BigInt(level)]),
};

// Lean IMT over `leaves` (zk-kit semantics: a node without a right sibling passes up). Returns the root and the
// path of `index` padded to MAX_DEPTH, with the index bits the circuits read.
export function leanPath(family, leaves, index) {
  if (leaves.length === 0) throw new Error('leanPath: empty tree has no root');
  if (index < 0 || index >= leaves.length) throw new Error(`leanPath: index ${index} outside ${leaves.length} leaves`);
  const hash = FAMILY[family];
  let level = leaves.map(BigInt);
  let i = index;
  const siblings = [];
  for (let d = 0; level.length > 1; d++) {
    const sib = i ^ 1;
    siblings.push(sib < level.length ? level[sib] : 0n);
    const next = [];
    for (let k = 0; k < level.length; k += 2) next.push(k + 1 < level.length ? hash(level[k], level[k + 1], d) : level[k]);
    level = next;
    i >>= 1;
  }
  while (siblings.length < MAX_DEPTH) siblings.push(0n);
  return { root: level[0], index: BigInt(index), siblings };
}

// Root recomputed from (leaf, index, siblings) as the circuits do: a zero sibling passes the node up, otherwise the
// index bit orders the pair. The Howl family also refuses a right child at an empty level (non-canonical index).
export function rootFromPath(family, leaf, index, siblings) {
  const hash = FAMILY[family];
  let node = BigInt(leaf);
  for (let d = 0; d < MAX_DEPTH; d++) {
    const bit = (BigInt(index) >> BigInt(d)) & 1n;
    const sib = BigInt(siblings[d]);
    if (sib === 0n) {
      if (family === 'howl' && bit) throw new Error(`rootFromPath: right child at empty level ${d}`);
      continue;
    }
    node = bit ? hash(sib, node, d) : hash(node, sib, d);
  }
  return node;
}

export function ppSetLeaf(leafRule, label) {
  if (leafRule === LEAF_RULE_PP_V1) return label;
  if (leafRule === LEAF_RULE_PP_V2) return poseidon1([label]);
  throw new Error(`ppSetLeaf: unknown leaf rule ${leafRule}`);
}

export const ruleHash = (kind, words) => howlHash(TAG.RULE, [kind, ...words]);
export const policyLabelRule = (label, leafRule) =>
  ruleHash(KIND_POLICY, [ASF_POLICY_LABEL, label, leafRule, 0n, 0n, 0n, 0n, 0n]);
export const noteCore = (n) =>
  howlHash(TAG.CORE, [n.note_version, n.note_type, n.conditions_hash, n.owner, n.psi, n.parents, n.c_mint_x]);
export const noteLeaf = (n) => howlHash(TAG.LEAF, [noteCore(n), n.asset_id, n.value]);
export const indexedLeaf = (value, next) => howlHash(TAG.INDEXED_LEAF, [value, next]);

// Sorted exclusion list: leaves [(0, v1), (v1, v2), ..., (vn, 0)] for the ascending distinct values v1..vn.
export function exclusionLeaves(values) {
  const sorted = [...new Set(values.map(BigInt))].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  if (sorted.some((v) => v === 0n || v >= R)) throw new Error('exclusion values must be in [1, r)');
  const chain = [0n, ...sorted];
  return chain.map((v, i) => ({ value: v, next: i + 1 < chain.length ? chain[i + 1] : 0n }));
}

export function exclusionWitness(values, x) {
  const list = exclusionLeaves(values);
  const lowIndex = list.findIndex((l) => l.value < x && (l.next === 0n || x < l.next));
  if (lowIndex < 0) throw new Error('exclusionWitness: x is on the list');
  const path = leanPath('howl', list.map((l) => indexedLeaf(l.value, l.next)), lowIndex);
  return { root: path.root, low: list[lowIndex], index: path.index, siblings: path.siblings };
}

// Canonical snapshot (ASF-1 section 6): sorted keys, decimal strings, sha256 over the UTF-8 JSON.
export function snapshot(descriptor, leaves) {
  const body = JSON.stringify({ asf: 1, descriptor, leaves: leaves.map((x) => BigInt(x).toString()) });
  return { body, sha256: '0x' + createHash('sha256').update(body).digest('hex') };
}

export const bindingHowl = (psi, context) => howlHash(TAG.BIND, [psi, context]);
export const bindingHowlSubject = (subject, salt, context) => howlHash(TAG.BIND, [subject, salt, context]);
export const bindingPp = (label, salt, context) => circomPoseidon3([label, salt, context]);

const hex = (x) => '0x' + BigInt(x).toString(16);
function toml(v) {
  if (Array.isArray(v)) return '[' + v.map((x) => `"${hex(x)}"`).join(', ') + ']';
  return `"${hex(v)}"`;
}

// Proves `inputs` for circuit `pkg`; returns { proof: Buffer, publics: bigint[] }.
export function prove(pkg, inputs) {
  const scratch = mkdtempSync(join(ROOT, 'runs', `prove-${pkg}-`));
  const name = scratch.split('/').pop();
  const dir = join(CIRCUITS, pkg);
  const lines = [];
  const tables = [];
  for (const [k, v] of Object.entries(inputs)) {
    if (v !== null && typeof v === 'object' && !Array.isArray(v)) {
      tables.push(`[${k}]\n` + Object.entries(v).map(([kk, vv]) => `${kk} = ${toml(vv)}`).join('\n'));
    } else lines.push(`${k} = ${toml(v)}`);
  }
  writeFileSync(join(dir, `${name}.toml`), lines.join('\n') + '\n' + tables.join('\n') + '\n');
  try {
    execFileSync(NARGO, ['execute', '--silence-warnings', '-p', name, name], { cwd: dir, stdio: ['ignore', 'pipe', 'pipe'] });
  } finally {
    rmSync(join(dir, `${name}.toml`), { force: true });
  }
  const target = join(CIRCUITS, 'target');
  const t0 = process.hrtime.bigint();
  execFileSync(BB, ['prove', '-b', join(target, `${pkg}.json`), '-w', join(target, `${name}.gz`),
    '-k', join(target, `${pkg}-vk`, 'vk'), '-o', scratch, '-t', 'evm'], { stdio: ['ignore', 'pipe', 'pipe'] });
  const proveMs = Number(process.hrtime.bigint() - t0) / 1e6;
  rmSync(join(target, `${name}.gz`), { force: true });
  const proof = readFileSync(join(scratch, 'proof'));
  const pubBytes = readFileSync(join(scratch, 'public_inputs'));
  rmSync(scratch, { recursive: true, force: true });
  const publics = [];
  for (let i = 0; i < pubBytes.length; i += 32) publics.push(BigInt('0x' + pubBytes.subarray(i, i + 32).toString('hex')));
  return { proof, publics, proveMs };
}
