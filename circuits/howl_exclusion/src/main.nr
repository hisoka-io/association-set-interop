// A Howl-format note proves its leaf is NOT in an exclusion list published as a sorted (indexed) tree in the Howl
// family: the note's leaf sits under the state root, and a low leaf of the exclusion tree brackets it.
use asf::{howl, indexed, MAX_DEPTH, TAG_BIND};

fn main(
    state_root: pub Field,
    deny_root: pub Field,
    context: pub Field,
    binding: pub Field,
    note: howl::Note,
    leaf_index: Field,
    state_siblings: [Field; MAX_DEPTH],
    low_value: Field,
    low_next: Field,
    low_index: Field,
    deny_siblings: [Field; MAX_DEPTH],
) {
    let leaf = note.leaf();
    assert(howl::lean_imt_root(leaf, leaf_index, state_siblings) == state_root, "note not under state root");
    assert(
        indexed::non_member_root(leaf, low_value, low_next, low_index, deny_siblings) == deny_root,
        "low leaf not under deny root",
    );
    assert(howl::hash(TAG_BIND, [note.psi, context]) == binding, "binding");
}

fn sample() -> howl::Note {
    howl::Note {
        note_version: 1,
        asset_id: 0x11234567890123456789012345678901234567890,
        note_type: 0,
        conditions_hash: 0,
        value: 100,
        owner: 0x11,
        psi: 0x22,
        parents: 0,
        c_mint_x: 0x33,
    }
}

#[test]
fn accepts_with_sentinel_only_list() {
    let note = sample();
    let leaf = note.leaf();
    let s = [0; MAX_DEPTH];
    main(leaf, indexed::leaf(0, 0), 9, howl::hash(TAG_BIND, [note.psi, 9]), note, 0, s, 0, 0, 0, s);
}

#[test(should_fail_with = "x is not below the low leaf's next value")]
fn refuses_a_listed_leaf() {
    let note = sample();
    let leaf = note.leaf();
    // List {0 -> leaf}: leaves (0, leaf) and (leaf, 0). Proving with the low leaf (0, leaf) must fail.
    let (l0, l1) = (indexed::leaf(0, leaf), indexed::leaf(leaf, 0));
    let deny_root = howl::hash(0, [l0, l1, 0]);
    let s = [0; MAX_DEPTH];
    let mut ds = [0; MAX_DEPTH];
    ds[0] = l1;
    main(leaf, deny_root, 9, howl::hash(TAG_BIND, [note.psi, 9]), note, 0, s, 0, leaf, 0, ds);
}

#[test(should_fail_with = "note not under state root")]
fn refuses_a_note_outside_the_state_tree() {
    let note = sample();
    let leaf = note.leaf();
    let s = [0; MAX_DEPTH];
    main(leaf + 1, indexed::leaf(0, 0), 9, howl::hash(TAG_BIND, [note.psi, 9]), note, 0, s, 0, 0, 0, s);
}

#[test(should_fail_with = "binding")]
fn refuses_a_wrong_binding() {
    let note = sample();
    let leaf = note.leaf();
    let s = [0; MAX_DEPTH];
    main(leaf, indexed::leaf(0, 0), 9, howl::hash(TAG_BIND, [note.psi, 10]), note, 0, s, 0, 0, 0, s);
}
