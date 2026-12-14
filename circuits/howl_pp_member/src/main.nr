// A Howl-format note proves that the Privacy Pools label it carries sits in a Privacy Pools ASP root.
// The label rides in the note's rule slot as a POLICY rule with words [ASF_POLICY_LABEL, label, leaf_rule, 0, ...],
// so it is committed in the leaf. Statement: the note's leaf sits under the Howl state root; its rule slot opens to
// that POLICY rule; the ASP leaf of the label (by leaf_rule) sits under asp_root; binding = H_BIND([psi, context]).
use asf::{ASF_POLICY_LABEL, howl, MAX_DEPTH, pp, TAG_BIND};

fn main(
    state_root: pub Field,
    asp_root: pub Field,
    leaf_rule: pub Field,
    context: pub Field,
    binding: pub Field,
    note: howl::Note,
    label: Field,
    leaf_index: Field,
    state_siblings: [Field; MAX_DEPTH],
    asp_index: Field,
    asp_siblings: [Field; MAX_DEPTH],
) {
    assert(note.note_version == 1, "note_version");
    let words = [ASF_POLICY_LABEL, label, leaf_rule, 0, 0, 0, 0, 0];
    assert(note.conditions_hash == howl::rule_hash(howl::KIND_POLICY, words), "rule slot is not this label");
    assert(howl::lean_imt_root(note.leaf(), leaf_index, state_siblings) == state_root, "note not under state root");
    assert(pp::lean_imt_root(pp::set_leaf(leaf_rule, label), asp_index, asp_siblings) == asp_root, "label not in ASP");
    assert(howl::hash(TAG_BIND, [note.psi, context]) == binding, "binding");
}

fn sample(label: Field, leaf_rule: Field) -> howl::Note {
    howl::Note {
        note_version: 1,
        asset_id: 0x11234567890123456789012345678901234567890,
        note_type: 0,
        conditions_hash: howl::rule_hash(
            howl::KIND_POLICY,
            [ASF_POLICY_LABEL, label, leaf_rule, 0, 0, 0, 0, 0],
        ),
        value: 100,
        owner: 0x11,
        psi: 0x22,
        parents: 0,
        c_mint_x: 0x33,
    }
}

struct W {
    state_root: Field,
    asp_root: Field,
    leaf_rule: Field,
    binding: Field,
    note: howl::Note,
    label: Field,
    state_siblings: [Field; MAX_DEPTH],
    asp_siblings: [Field; MAX_DEPTH],
}

// The note is leaf 1 of a two-leaf state tree; the label is leaf 1 of a two-leaf ASP set.
fn valid(leaf_rule: Field) -> W {
    let label = 777;
    let note = sample(label, leaf_rule);
    let mut state_siblings = [0; MAX_DEPTH];
    state_siblings[0] = 5;
    let mut asp_siblings = [0; MAX_DEPTH];
    asp_siblings[0] = 6;
    W {
        state_root: howl::hash(0, [5, note.leaf(), 0]),
        asp_root: poseidon::poseidon::bn254::hash_2([6, pp::set_leaf(leaf_rule, label)]),
        leaf_rule,
        binding: howl::hash(TAG_BIND, [note.psi, 9]),
        note,
        label,
        state_siblings,
        asp_siblings,
    }
}

fn run(w: W) {
    main(
        w.state_root,
        w.asp_root,
        w.leaf_rule,
        9,
        w.binding,
        w.note,
        w.label,
        1,
        w.state_siblings,
        1,
        w.asp_siblings,
    );
}

#[test]
fn accepts_v1_and_v2_sets() {
    run(valid(1));
    run(valid(2));
}

#[test(should_fail_with = "label not in ASP")]
fn refuses_label_outside_the_set() {
    let mut w = valid(2);
    w.asp_siblings[0] = 7;
    run(w);
}

#[test(should_fail_with = "rule slot is not this label")]
fn refuses_a_label_the_note_does_not_carry() {
    let mut w = valid(2);
    w.label = 778;
    run(w);
}

#[test(should_fail_with = "rule slot is not this label")]
fn refuses_switching_the_leaf_rule() {
    let mut w = valid(2);
    w.leaf_rule = 1;
    w.asp_root = poseidon::poseidon::bn254::hash_2([6, 777]);
    run(w);
}

#[test(should_fail_with = "note not under state root")]
fn refuses_a_note_outside_the_state_tree() {
    let mut w = valid(1);
    w.note.value = 101;
    run(w);
}

#[test(should_fail_with = "binding")]
fn refuses_a_wrong_binding() {
    let mut w = valid(1);
    w.binding = w.binding + 1;
    run(w);
}
