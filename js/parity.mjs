// Parity checks of the JavaScript reference against fixed literals and against @zk-kit/lean-imt. Exit 1 on any miss.
import { LeanIMT } from '@zk-kit/lean-imt';
import { poseidon2 as circomPoseidon2 } from 'poseidon-lite';
import { FAMILY, leanPath, noteCore, noteLeaf, rootFromPath, ruleHash } from './asf.mjs';

let fails = 0;
const eq = (name, got, want) => {
  const ok = BigInt(got) === BigInt(want);
  if (!ok) fails++;
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${ok ? '' : ` got ${got} want ${want}`}`);
};

// Howl literals: packages/circuits/shared/src/{lib,note,rule}.nr at b17ae056.
const s = Array(8).fill(0n);
s[0] = 3n;
s[1] = 0x038682aa1cb5ae4e0a3f13da432a95c77c5c111f6f030faf9cad641ce1ed7383n;
s[2] = 0x232400b3cca0da78d26295f345d21e9bf8949238bee02b285140ebf183119982n;
let node = 4n;
for (let i = 0; i < 3; i++) node = (3n >> BigInt(i)) & 1n ? FAMILY.howl(s[i], node, i) : FAMILY.howl(node, s[i], i);
eq('howl tree kat (lib.nr)', node, 0x0738cba9a9f3e94b55b9a591c0f0dbd3567358ec0c204e21f565c9d3a744fc3cn);
const kat = {
  note_version: 1n, asset_id: 0x11234567890123456789012345678901234567890n, note_type: 0n, conditions_hash: 0n,
  value: 100n, owner: 0x11n, psi: 0x22n, parents: 0x400000002n, c_mint_x: 0x33n,
};
eq('howl note core kat (note.nr)', noteCore(kat), 0x15a902478071f70c9d4a62584831a0c955e50d6abc2570830179d8a5f4227ad4n);
eq('howl note leaf kat (note.nr)', noteLeaf(kat), 0x17eef6ad7d0372bddde44726362c8d7200746a5a3c3b38d52bae26eb8a65aaben);
eq('howl rule kat timelock (rule.nr)', ruleHash(1n, [1900000000n, 0n, 0n, 0n, 0n, 0n, 0n, 0n]),
  0x1403beee5af1d04509a9463e56d956a64b11b420d52cff8e062410828d6ccc29n);
eq('howl rule kat full width (rule.nr)', ruleHash(8n, [1n, 2n, 3n, 4n, 5n, 6n, 7n, 8n]),
  0x266d1d0f3e6f9cb0c7d9c32a2504ea7b38a9d9690d73953a5570bd0ca557eae0n);

// circomlib Poseidon literal, the same value as the Noir test asf::pp::poseidon_matches_circomlib.
eq('circomlib poseidon(1,2)', circomPoseidon2([1n, 2n]),
  7853200120776062878684798364095072458815029376092732009249414926327459813530n);

// PP family against @zk-kit/lean-imt 2.2.4 (the version core-sdk pins), every size 1..40, every index. Each path is
// checked three ways: the root recomputed from (leaf, index, siblings) equals the zk-kit root, the non-zero siblings
// equal zk-kit's generateProof siblings, and zk-kit's own verifyProof accepts its proof.
let ppChecked = 0;
for (let n = 1; n <= 40; n++) {
  const leaves = Array.from({ length: n }, (_, i) => BigInt(1000 + 7 * i));
  const tree = new LeanIMT((a, b) => circomPoseidon2([a, b]), leaves);
  for (let i = 0; i < n; i++) {
    const p = leanPath('pp', leaves, i);
    const zk = tree.generateProof(i);
    const ours = p.siblings.filter((x) => x !== 0n);
    const sameSiblings = ours.length === zk.siblings.length && ours.every((x, k) => x === BigInt(zk.siblings[k]));
    const ok = p.root === tree.root && rootFromPath('pp', leaves[i], p.index, p.siblings) === tree.root
      && sameSiblings && tree.verifyProof(zk);
    if (!ok) { fails++; console.log(`FAIL pp lean path n=${n} i=${i}`); }
    ppChecked++;
  }
}
console.log(`ok   pp lean-imt paths against @zk-kit/lean-imt: ${ppChecked} paths (root from path, siblings, verifyProof)`);

// Howl family: every path recomputes the full-tree root, and a flipped index bit at an empty level is refused.
let howlChecked = 0;
for (let n = 1; n <= 24; n++) {
  const leaves = Array.from({ length: n }, (_, i) => BigInt(5000 + 11 * i));
  for (let i = 0; i < n; i++) {
    const p = leanPath('howl', leaves, i);
    if (rootFromPath('howl', leaves[i], p.index, p.siblings) !== p.root) {
      fails++; console.log(`FAIL howl lean path n=${n} i=${i}`);
    }
    howlChecked++;
  }
}
let refused = false;
try { rootFromPath('howl', 1n, 1n, Array(32).fill(0n)); } catch { refused = true; }
if (!refused) { fails++; console.log('FAIL howl right child at empty level accepted'); }
console.log(`ok   howl lean paths recompute the root: ${howlChecked} paths; right child at empty level refused: ${refused}`);
if (fails) { console.log(`parity: ${fails} failure(s)`); process.exit(1); }
console.log('parity: all checks passed');
