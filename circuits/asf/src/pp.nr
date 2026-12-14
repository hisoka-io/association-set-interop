// SPDX-License-Identifier: Apache-2.0
//! Privacy Pools family: zk-kit LeanIMT with circomlib Poseidon (noir-lang/poseidon bn254, circomlib constants), as
//! in privacy-pools-core circuits/merkleTree.circom and the v2 core-sdk MerkleService (@zk-kit/lean-imt 2.2.4).
use crate::{LEAF_RULE_PP_V1, LEAF_RULE_PP_V2, MAX_DEPTH};
use poseidon::poseidon::bn254::{hash_1, hash_2};

// A zero sibling passes the node up unhashed; otherwise parent = Poseidon(left, right) ordered by the index bit. The
// pair is selected before the single hash because constrained Noir evaluates both arms of an `if`.
pub fn lean_imt_root(leaf: Field, index: Field, siblings: [Field; MAX_DEPTH]) -> Field {
    let bits: [bool; MAX_DEPTH] = index.to_le_bits();
    let mut node = leaf;
    for i in 0..MAX_DEPTH {
        let sibling = siblings[i];
        let (left, right) = if bits[i] {
            (sibling, node)
        } else {
            (node, sibling)
        };
        let hashed = hash_2([left, right]);
        node = if sibling == 0 { node } else { hashed };
    }
    node
}

// The set leaf a Privacy Pools ASP stores for a deposit label.
pub fn set_leaf(leaf_rule: Field, label: Field) -> Field {
    assert((leaf_rule == LEAF_RULE_PP_V1) | (leaf_rule == LEAF_RULE_PP_V2), "unknown leaf rule");
    let hashed = hash_1([label]);
    if leaf_rule == LEAF_RULE_PP_V2 {
        hashed
    } else {
        label
    }
}

#[test]
fn poseidon_matches_circomlib() {
    assert(
        hash_1([1]) == 18586133768512220936620570745912940619677854269274689475585506675881198879027,
    );
    assert(
        hash_2([1, 2]) == 7853200120776062878684798364095072458815029376092732009249414926327459813530,
    );
}

#[test]
fn lean_imt_three_leaves() {
    let (a, b, c) = (11, 22, 33);
    let ab = hash_2([a, b]);
    let root = hash_2([ab, c]);
    let mut s = [0; MAX_DEPTH];
    s[0] = b;
    s[1] = c;
    assert(lean_imt_root(a, 0, s) == root);
    let mut sc = [0; MAX_DEPTH];
    sc[1] = ab;
    assert(lean_imt_root(c, 2, sc) == root);
}

#[test]
fn set_leaf_rules() {
    assert(set_leaf(LEAF_RULE_PP_V1, 777) == 777);
    assert(set_leaf(LEAF_RULE_PP_V2, 777) == hash_1([777]));
}

#[test(should_fail_with = "unknown leaf rule")]
fn set_leaf_refuses_unknown_rule() {
    let _ = set_leaf(3, 777);
}
