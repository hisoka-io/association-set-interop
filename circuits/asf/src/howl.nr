// SPDX-License-Identifier: Apache-2.0
//! Howl family: the parts of the Howl note format (hisoka-io/darkpool at b17ae056, Apache-2.0) a membership proof
//! needs, ported from packages/circuits/shared/src/{sponge,lib,note,rule,tags}.nr. Known-answer tests below are the
//! upstream literals, so a drift from Howl's own hashing fails here.
use crate::MAX_DEPTH;
use std::hash::poseidon2_permutation;

pub global TWO_POW_64: Field = 18446744073709551616;
global RATE: u32 = 3;

pub global TAG_CORE: Field = 0xa9d4f7b128b7a98a; // "hisoka.howl.core"
pub global TAG_LEAF: Field = 0x450c025ae6a1c343; // "hisoka.howl.leaf"
pub global TAG_RULE: Field = 0x615ec4df74acccdd; // "hisoka.howl.rule"

pub global KIND_POLICY: Field = 6;
pub global RULE_WORDS: u32 = 8;

// Poseidon2 (t = 4, rate 3) sponge with IV = len * 2^64 + tag in the capacity word (sponge.nr::hash).
pub fn hash<let N: u32>(tag: Field, input: [Field; N]) -> Field {
    let mut state: [Field; 4] = [0, 0, 0, (N as Field) * TWO_POW_64 + tag];
    for chunk in 0..(N / RATE) {
        for i in 0..RATE {
            state[i] += input[chunk * RATE + i];
        }
        state = poseidon2_permutation(state);
    }
    let rem = N % RATE;
    if (N == 0) | (rem != 0) {
        for j in 0..RATE {
            if j < rem {
                state[j] += input[(N / RATE) * RATE + j];
            }
        }
        state = poseidon2_permutation(state);
    }
    state[0]
}

// Lean IMT with the level bound into every node: parent = Poseidon2([left, right, level]) untagged; a zero sibling
// passes the node up and forbids a right-child bit at that level (lib.nr::lean_imt_inclusion_proof).
pub fn lean_imt_root(leaf: Field, index: Field, siblings: [Field; MAX_DEPTH]) -> Field {
    let bits: [bool; MAX_DEPTH] = index.to_le_bits();
    let mut node = leaf;
    for i in 0..MAX_DEPTH {
        let sibling = siblings[i];
        if sibling != 0 {
            let bit = bits[i] as Field;
            let left = node + bit * (sibling - node);
            let right = node + sibling - left;
            node = hash(0, [left, right, i as Field]);
        } else {
            assert(!bits[i], "non-canonical leaf index: right child at empty level");
        }
    }
    node
}

pub struct Note {
    pub note_version: Field,
    pub asset_id: Field,
    pub note_type: Field,
    pub conditions_hash: Field,
    pub value: u128,
    pub owner: Field,
    pub psi: Field,
    pub parents: Field,
    pub c_mint_x: Field,
}

impl Note {
    pub fn core(self) -> Field {
        hash(
            TAG_CORE,
            [
                self.note_version, self.note_type, self.conditions_hash, self.owner, self.psi,
                self.parents, self.c_mint_x,
            ],
        )
    }

    pub fn leaf(self) -> Field {
        hash(TAG_LEAF, [self.core(), self.asset_id, self.value as Field])
    }
}

pub fn rule_hash(kind: Field, words: [Field; RULE_WORDS]) -> Field {
    hash(
        TAG_RULE,
        [kind, words[0], words[1], words[2], words[3], words[4], words[5], words[6], words[7]],
    )
}

#[test]
fn kat_howl_tree() {
    let mut siblings = [0; MAX_DEPTH];
    siblings[0] = 3;
    siblings[1] = 0x038682aa1cb5ae4e0a3f13da432a95c77c5c111f6f030faf9cad641ce1ed7383;
    siblings[2] = 0x232400b3cca0da78d26295f345d21e9bf8949238bee02b285140ebf183119982;
    assert(
        lean_imt_root(4, 3, siblings)
            == 0x0738cba9a9f3e94b55b9a591c0f0dbd3567358ec0c204e21f565c9d3a744fc3c,
    );
}

#[test(should_fail_with = "non-canonical leaf index")]
fn howl_tree_refuses_right_child_at_empty_level() {
    let mut siblings = [0; MAX_DEPTH];
    siblings[0] = 3;
    let _ = lean_imt_root(4, 3, siblings);
}

#[test]
fn kat_howl_note() {
    let note = Note {
        note_version: 1,
        asset_id: 0x11234567890123456789012345678901234567890,
        note_type: 0,
        conditions_hash: 0,
        value: 100,
        owner: 0x11,
        psi: 0x22,
        parents: 0x400000002,
        c_mint_x: 0x33,
    };
    assert(note.core() == 0x15a902478071f70c9d4a62584831a0c955e50d6abc2570830179d8a5f4227ad4);
    assert(note.leaf() == 0x17eef6ad7d0372bddde44726362c8d7200746a5a3c3b38d52bae26eb8a65aabe);
}

#[test]
fn kat_howl_rule() {
    assert(
        rule_hash(1, [1900000000, 0, 0, 0, 0, 0, 0, 0])
            == 0x1403beee5af1d04509a9463e56d956a64b11b420d52cff8e062410828d6ccc29,
    );
    assert(
        rule_hash(8, [1, 2, 3, 4, 5, 6, 7, 8])
            == 0x266d1d0f3e6f9cb0c7d9c32a2504ea7b38a9d9690d73953a5570bd0ca557eae0,
    );
}
