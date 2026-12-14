// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity 0.8.28;

import {IAssociationSetSource} from "./AssociationSetSources.sol";

/// @notice An exclusion list in the Howl tree family (sorted leaves, spec/ASF-1.md section 4). The publisher posts the
/// root of the whole sorted list with the sha256 of its canonical snapshot. Only the latest root is accepted: an
/// older exclusion root would let a leaf listed since then pass.
contract ExclusionRootRegistry is IAssociationSetSource {
  uint256 internal constant SNARK_SCALAR_FIELD =
    21888242871839275222246405745257275088548364400416034343698204186575808495617;

  address public immutable PUBLISHER;
  uint256 public latestRoot;
  uint256 public rootCount;

  event ExclusionRootPublished(uint256 indexed index, uint256 root, bytes32 snapshotSha256);

  error NotPublisher();
  error EmptyRoot();
  error RootOutOfField();

  constructor(address publisher) {
    PUBLISHER = publisher;
  }

  function publish(uint256 root, bytes32 snapshotSha256) external {
    if (msg.sender != PUBLISHER) revert NotPublisher();
    if (root == 0) revert EmptyRoot();
    if (root >= SNARK_SCALAR_FIELD) revert RootOutOfField();
    latestRoot = root;
    emit ExclusionRootPublished(rootCount++, root, snapshotSha256);
  }

  function isAcceptedRoot(uint256 root) external view returns (bool) {
    return root != 0 && root == latestRoot;
  }
}
