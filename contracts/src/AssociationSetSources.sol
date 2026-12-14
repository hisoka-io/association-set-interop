// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity 0.8.28;

/// @notice Where an association-set root is published. One adapter per publisher keeps the gate independent of
/// each publisher's ABI and root-acceptance rule (spec/ASF-1.md section 5).
interface IAssociationSetSource {
  /// @return True when `root` is a root a proof may be made against right now.
  function isAcceptedRoot(uint256 root) external view returns (bool);
}

/// @dev Privacy Pools v1 `Entrypoint` (privacy-pools-core): `latestRoot()` reverts with no root.
interface IPrivacyPoolsV1Entrypoint {
  function latestRoot() external view returns (uint256);
}

/// @dev Privacy Pools v2 `ASPRegistry` ABI: `latestASPRoot()` reverts with no root.
interface IPrivacyPoolsV2AspRegistry {
  function latestASPRoot() external view returns (uint256);
}

/// @notice Privacy Pools v1 accepts only the latest ASP root (`PrivacyPool.withdraw`), so this adapter does too.
contract PrivacyPoolsV1AspSource is IAssociationSetSource {
  IPrivacyPoolsV1Entrypoint public immutable ENTRYPOINT;

  constructor(IPrivacyPoolsV1Entrypoint entrypoint) {
    ENTRYPOINT = entrypoint;
  }

  function isAcceptedRoot(uint256 root) external view returns (bool) {
    if (root == 0) return false;
    try ENTRYPOINT.latestRoot() returns (uint256 latest) {
      return latest == root;
    } catch {
      return false;
    }
  }
}

/// @notice Privacy Pools v2 accepts only `latestASPRoot()` (`PoolVault`), so this adapter does too.
contract PrivacyPoolsV2AspSource is IAssociationSetSource {
  IPrivacyPoolsV2AspRegistry public immutable REGISTRY;

  constructor(IPrivacyPoolsV2AspRegistry registry) {
    REGISTRY = registry;
  }

  function isAcceptedRoot(uint256 root) external view returns (bool) {
    if (root == 0) return false;
    try REGISTRY.latestASPRoot() returns (uint256 latest) {
      return latest == root;
    } catch {
      return false;
    }
  }
}
