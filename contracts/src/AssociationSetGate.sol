// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity 0.8.28;

import {IAssociationSetSource} from "./AssociationSetSources.sol";
import {IStateRoots} from "./StateRoots.sol";

interface IHonkVerifier {
  function verify(bytes calldata proof, bytes32[] calldata publicInputs) external view returns (bool);
}

/// @notice One proof-of-membership entry point over several association sets (spec/ASF-1.md section 5). Each set
/// names its statement kind, its root source and its verifier once, at registration. Every check fails closed: an
/// unknown set, a root the source does not accept, an unknown state root, an input outside the field or a proof the
/// verifier refuses reverts.
contract AssociationSetGate {
  uint256 internal constant SNARK_SCALAR_FIELD =
    21888242871839275222246405745257275088548364400416034343698204186575808495617;

  enum Kind {
    None,
    PpLabel, // circuits/howl_pp_member: publics [state_root, asp_root, leaf_rule, context, binding]
    HowlExclusion // circuits/howl_exclusion: publics [state_root, deny_root, context, binding]
  }

  struct SetConfig {
    Kind kind;
    uint8 leafRule; // 1 = Privacy Pools v1 (leaf = label), 2 = v2 (leaf = Poseidon(label)); 0 for exclusion sets
    IAssociationSetSource source;
    IHonkVerifier verifier;
  }

  address public immutable ADMIN;
  IStateRoots public immutable STATE_ROOTS;
  mapping(bytes32 => SetConfig) public sets;
  mapping(uint256 => mapping(bytes32 => uint256)) public attestedRoot;

  event SetRegistered(bytes32 indexed setId, Kind kind, uint8 leafRule, address source, address verifier);
  event MembershipAttested(bytes32 indexed setId, uint256 indexed binding, uint256 setRoot, uint256 stateRoot);

  error NotAdmin();
  error SetExists();
  error BadSetConfig();
  error UnknownSet();
  error SetRootNotAccepted();
  error StateRootUnknown();
  error InputOutOfField();
  error ProofRejected();

  constructor(address admin, IStateRoots stateRoots) {
    ADMIN = admin;
    STATE_ROOTS = stateRoots;
  }

  function registerSet(bytes32 setId, SetConfig calldata config) external {
    if (msg.sender != ADMIN) revert NotAdmin();
    if (sets[setId].kind != Kind.None) revert SetExists();
    bool ruleOk = config.kind == Kind.PpLabel
      ? (config.leafRule == 1 || config.leafRule == 2)
      : (config.kind == Kind.HowlExclusion && config.leafRule == 0);
    if (!ruleOk || address(config.source) == address(0) || address(config.verifier) == address(0)) {
      revert BadSetConfig();
    }
    sets[setId] = config;
    emit SetRegistered(setId, config.kind, config.leafRule, address(config.source), address(config.verifier));
  }

  /// @notice The context a caller must prove under for `attest`: binds the proof to this chain, gate and caller.
  function contextFor(address caller) public view returns (uint256) {
    return uint256(keccak256(abi.encode(block.chainid, address(this), caller))) % SNARK_SCALAR_FIELD;
  }

  /// @notice Reverts unless `proof` shows a note under `stateRoot` is a member of (or, for an exclusion set, absent
  /// from) the set `setId` at `setRoot`.
  function verifyMembership(
    bytes32 setId,
    uint256 stateRoot,
    uint256 setRoot,
    uint256 context,
    uint256 binding,
    bytes calldata proof
  ) public view {
    SetConfig memory config = sets[setId];
    if (config.kind == Kind.None) revert UnknownSet();
    if (
      stateRoot >= SNARK_SCALAR_FIELD || setRoot >= SNARK_SCALAR_FIELD || context >= SNARK_SCALAR_FIELD
        || binding >= SNARK_SCALAR_FIELD
    ) revert InputOutOfField();
    if (!config.source.isAcceptedRoot(setRoot)) revert SetRootNotAccepted();
    if (!STATE_ROOTS.isKnownRoot(stateRoot)) revert StateRootUnknown();

    bytes32[] memory publics;
    if (config.kind == Kind.PpLabel) {
      publics = new bytes32[](5);
      publics[0] = bytes32(stateRoot);
      publics[1] = bytes32(setRoot);
      publics[2] = bytes32(uint256(config.leafRule));
      publics[3] = bytes32(context);
      publics[4] = bytes32(binding);
    } else {
      publics = new bytes32[](4);
      publics[0] = bytes32(stateRoot);
      publics[1] = bytes32(setRoot);
      publics[2] = bytes32(context);
      publics[3] = bytes32(binding);
    }
    try config.verifier.verify(proof, publics) returns (bool ok) {
      if (!ok) revert ProofRejected();
    } catch {
      revert ProofRejected();
    }
  }

  /// @notice Verifies under the caller's own context and records the set root the binding was shown against.
  function attest(bytes32 setId, uint256 stateRoot, uint256 setRoot, uint256 binding, bytes calldata proof) external {
    uint256 context = contextFor(msg.sender);
    verifyMembership(setId, stateRoot, setRoot, context, binding, proof);
    attestedRoot[binding][setId] = setRoot;
    emit MembershipAttested(setId, binding, setRoot, stateRoot);
  }
}
