//! Association-set format (ASF-1) gadgets: the two tree families an association set can be published in, the leaf
//! rules each family uses, a sorted (indexed) leaf for exclusion lists, and the parts of the Howl note format a
//! membership proof opens. Spec: spec/ASF-1.md.
pub mod pp;
pub mod howl;
pub mod indexed;

pub global MAX_DEPTH: u32 = 32;

// Leaf rules (ASF-1 section 3). The numbers are public inputs of the circuits and words of the POLICY rule.
pub global LEAF_RULE_PP_V1: Field = 1; // leaf = label (Privacy Pools v1 ASP)
pub global LEAF_RULE_PP_V2: Field = 2; // leaf = Poseidon(label) (Privacy Pools v2 ASP)

// POLICY rule words for a label that rides in a Howl-format note: [ASF_POLICY_LABEL, label, leaf_rule, 0, ...].
pub global ASF_POLICY_LABEL: Field = 1;

// Capacity-word tags of this repo's own Poseidon2 sites: top 8 bytes of keccak256(label), as in Howl's sponge.
pub global TAG_BIND: Field = 0xbf469b747693a6f6; // "association-set-interop.bind"
pub global TAG_INDEXED_LEAF: Field = 0x0912eb89aa6f2c6b; // "association-set-interop.indexed.leaf"
