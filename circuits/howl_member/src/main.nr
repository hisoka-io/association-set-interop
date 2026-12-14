// Membership of a subject in an allow set published in the Howl tree family, alone: the same statement as pp_member
// with Howl's hashing, for a like-for-like cost comparison. Set leaf = subject.
use asf::{howl, MAX_DEPTH, TAG_BIND};

fn main(
    set_root: pub Field,
    context: pub Field,
    binding: pub Field,
    subject: Field,
    salt: Field,
    index: Field,
    siblings: [Field; MAX_DEPTH],
) {
    assert(howl::lean_imt_root(subject, index, siblings) == set_root, "subject not in set");
    assert(howl::hash(TAG_BIND, [subject, salt, context]) == binding, "binding");
}

#[test]
fn proves_membership() {
    let mut s = [0; MAX_DEPTH];
    s[0] = 5;
    let root = howl::hash(0, [5, 777, 0]);
    main(root, 9, howl::hash(TAG_BIND, [777, 1, 9]), 777, 1, 1, s);
}

#[test(should_fail_with = "binding")]
fn refuses_wrong_binding() {
    let mut s = [0; MAX_DEPTH];
    s[0] = 5;
    let root = howl::hash(0, [5, 777, 0]);
    main(root, 9, howl::hash(TAG_BIND, [777, 2, 9]), 777, 1, 1, s);
}

#[test(should_fail_with = "subject not in set")]
fn refuses_a_subject_outside_the_set() {
    let mut s = [0; MAX_DEPTH];
    s[0] = 5;
    let root = howl::hash(0, [5, 777, 0]);
    main(root, 9, howl::hash(TAG_BIND, [778, 1, 9]), 778, 1, 1, s);
}
