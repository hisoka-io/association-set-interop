//! Sorted (indexed) leaves for an exclusion list in the Howl tree family. Each leaf is H([value, next]) under its own
//! tag, so a leaf never equals an untagged node; next = 0 means "no larger value". The list starts with the sentinel
//! leaf (0, 0). Non-membership of x: a low leaf (v, n) sits in the tree with v < x and (n == 0 or x < n).
use crate::{MAX_DEPTH, TAG_INDEXED_LEAF};
use crate::howl;

pub fn leaf(value: Field, next: Field) -> Field {
    howl::hash(TAG_INDEXED_LEAF, [value, next])
}

// Root of the exclusion tree computed from the low leaf; the caller compares it with the published root.
pub fn non_member_root(
    x: Field,
    low_value: Field,
    low_next: Field,
    low_index: Field,
    siblings: [Field; MAX_DEPTH],
) -> Field {
    assert(low_value.lt(x), "low leaf value is not below x");
    assert((low_next == 0) | x.lt(low_next), "x is not below the low leaf's next value");
    howl::lean_imt_root(leaf(low_value, low_next), low_index, siblings)
}

#[test]
fn sentinel_only_tree_excludes_everything_nonzero() {
    let siblings = [0; MAX_DEPTH];
    assert(non_member_root(5, 0, 0, 0, siblings) == leaf(0, 0));
}

#[test]
fn two_entry_list() {
    // List {0 -> 10 -> 20}: leaves (0, 10), (10, 20), (20, 0) in insertion order 0, 1, 2.
    let (l0, l1, l2) = (leaf(0, 10), leaf(10, 20), leaf(20, 0));
    let n01 = howl::hash(0, [l0, l1, 0]);
    let root = howl::hash(0, [n01, l2, 1]);
    let mut s1 = [0; MAX_DEPTH];
    s1[0] = l0;
    s1[1] = l2;
    assert(non_member_root(15, 10, 20, 1, s1) == root);
    let mut s2 = [0; MAX_DEPTH];
    s2[1] = n01;
    assert(non_member_root(99, 20, 0, 2, s2) == root);
}

#[test(should_fail_with = "x is not below the low leaf's next value")]
fn member_value_is_refused() {
    // Index 0 with empty siblings is a canonical path, so only the upper-bound check can refuse x = next.
    let siblings = [0; MAX_DEPTH];
    let _ = non_member_root(20, 10, 20, 0, siblings);
}

#[test(should_fail_with = "low leaf value is not below x")]
fn low_value_equal_to_x_is_refused() {
    let siblings = [0; MAX_DEPTH];
    let _ = non_member_root(10, 10, 20, 0, siblings);
}
