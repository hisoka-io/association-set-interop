// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity 0.8.28;

/// @notice A local association-set registry with the Privacy Pools v2 `ASPRegistry` call shape
/// (`updateASPRoot(uint256,bytes)`, `latestASPRoot()`), so 0xbow's mock ASP can publish into it on a local chain.
/// Written for this repo; it is not the v2 contract. One postman, append-only root list.
contract LocalAspRegistry {
  uint256 internal constant SNARK_SCALAR_FIELD =
    21888242871839275222246405745257275088548364400416034343698204186575808495617;

  address public immutable POSTMAN;
  uint256[] internal roots;

  event ASPRootUpdated(uint256 root, bytes ipfsCID);

  error NotPostman();
  error EmptyRoot();
  error RootOutOfField();
  error EmptyCid();
  error NoRoot();

  constructor(address postman) {
    POSTMAN = postman;
  }

  function updateASPRoot(uint256 root, bytes calldata ipfsCID) external {
    if (msg.sender != POSTMAN) revert NotPostman();
    if (root == 0) revert EmptyRoot();
    if (root >= SNARK_SCALAR_FIELD) revert RootOutOfField();
    if (ipfsCID.length == 0) revert EmptyCid();
    roots.push(root);
    emit ASPRootUpdated(root, ipfsCID);
  }

  function latestASPRoot() external view returns (uint256) {
    if (roots.length == 0) revert NoRoot();
    return roots[roots.length - 1];
  }

  function rootCount() external view returns (uint256) {
    return roots.length;
  }
}
