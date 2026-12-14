// Membership of a label in a Privacy Pools ASP root, alone: the cost of one ASP check in the PP tree family.
// binding = Poseidon(label, salt, context) lets a verifier tie the proof to a context without learning the label.
use asf::{MAX_DEPTH, pp};
use poseidon::poseidon::bn254::hash_3;

fn main(
    set_root: pub Field,
    leaf_rule: pub Field,
    context: pub Field,
    binding: pub Field,
    label: Field,
    salt: Field,
    index: Field,
    siblings: [Field; MAX_DEPTH],
) {
    assert(pp::lean_imt_root(pp::set_leaf(leaf_rule, label), index, siblings) == set_root, "label not in set");
    assert(hash_3([label, salt, context]) == binding, "binding");
}

#[test]
fn proves_v2_membership() {
    let leaf = pp::set_leaf(2, 777);
    let mut s = [0; MAX_DEPTH];
    s[0] = 5;
    let root = poseidon::poseidon::bn254::hash_2([5, leaf]);
    main(root, 2, 9, hash_3([777, 1, 9]), 777, 1, 1, s);
}

#[test(should_fail_with = "label not in set")]
fn refuses_v1_rule_against_v2_root() {
    let leaf = pp::set_leaf(2, 777);
    let mut s = [0; MAX_DEPTH];
    s[0] = 5;
    let root = poseidon::poseidon::bn254::hash_2([5, leaf]);
    main(root, 1, 9, hash_3([777, 1, 9]), 777, 1, 1, s);
}

#[test(should_fail_with = "binding")]
fn refuses_a_wrong_binding() {
    let leaf = pp::set_leaf(2, 777);
    let mut s = [0; MAX_DEPTH];
    s[0] = 5;
    let root = poseidon::poseidon::bn254::hash_2([5, leaf]);
    main(root, 2, 9, hash_3([777, 2, 9]), 777, 1, 1, s);
}
