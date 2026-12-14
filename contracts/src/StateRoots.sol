// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity 0.8.28;

/// @notice The pool's known-root check, as the gate sees it.
interface IStateRoots {
  function isKnownRoot(uint256 root) external view returns (bool);
}

/// @notice Test fixture standing in for a Howl-format pool's state tree: an owner records roots computed off chain.
/// A real pool answers `isKnownRoot` from its own tree.
contract FixtureStateRoots is IStateRoots {
  address public immutable OWNER;
  mapping(uint256 => bool) internal known;

  error NotOwner();

  constructor(address owner) {
    OWNER = owner;
  }

  function record(uint256 root) external {
    if (msg.sender != OWNER) revert NotOwner();
    known[root] = true;
  }

  function isKnownRoot(uint256 root) external view returns (bool) {
    return root != 0 && known[root];
  }
}
