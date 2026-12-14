// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity 0.8.28;

import {Test, console2} from "forge-std/Test.sol";
import {ERC1967Proxy} from "@oz/proxy/ERC1967/ERC1967Proxy.sol";
import {Entrypoint} from "contracts/Entrypoint.sol";

import {
  IAssociationSetSource,
  IPrivacyPoolsV1Entrypoint,
  IPrivacyPoolsV2AspRegistry,
  PrivacyPoolsV1AspSource,
  PrivacyPoolsV2AspSource
} from "src/AssociationSetSources.sol";
import {AssociationSetGate, IHonkVerifier} from "src/AssociationSetGate.sol";
import {ExclusionRootRegistry} from "src/ExclusionRootRegistry.sol";
import {LocalAspRegistry} from "src/LocalAspRegistry.sol";
import {FixtureStateRoots} from "src/StateRoots.sol";
import {HowlExclusionVerifier} from "src/generated/HowlExclusionVerifier.sol";
import {HowlMemberVerifier} from "src/generated/HowlMemberVerifier.sol";
import {HowlPpMemberVerifier} from "src/generated/HowlPpMemberVerifier.sol";
import {PpMemberVerifier} from "src/generated/PpMemberVerifier.sol";

contract GateTest is Test {
  uint256 internal constant R = 21888242871839275222246405745257275088548364400416034343698204186575808495617;
  bytes32 internal constant SET_V1 = keccak256("pp-v1");
  bytes32 internal constant SET_V2 = keccak256("pp-v2");
  bytes32 internal constant SET_DENY = keccak256("howl-exclusion");
  address internal constant POSTMAN = address(0xA5);
  // js/fixtures.mjs proves howl_exclusion_attest under contextFor(ATTESTER) of a gate at GATE_AT on chain 31337.
  address internal constant GATE_AT = 0x6a7e000000000000000000000000000000006A7e;
  address internal constant ATTESTER = address(0xA77E57);

  struct Fixture {
    bytes proof;
    uint256[] publics;
  }

  AssociationSetGate internal gate;
  FixtureStateRoots internal stateRoots;
  LocalAspRegistry internal v2Registry;
  Entrypoint internal v1Entrypoint;
  ExclusionRootRegistry internal denyRegistry;
  HowlPpMemberVerifier internal ppVerifier;
  HowlExclusionVerifier internal denyVerifier;
  PpMemberVerifier internal ppOnlyVerifier;
  HowlMemberVerifier internal howlOnlyVerifier;

  function _fixture(string memory name) internal view returns (Fixture memory f) {
    string memory json = vm.readFile(string.concat(vm.projectRoot(), "/../runs/fixtures/", name, ".json"));
    f.proof = vm.parseJsonBytes(json, ".proof");
    string[] memory pubs = vm.parseJsonStringArray(json, ".publics");
    f.publics = new uint256[](pubs.length);
    for (uint256 i; i < pubs.length; i++) {
      f.publics[i] = vm.parseUint(pubs[i]);
    }
  }

  function _b32(uint256[] memory xs) internal pure returns (bytes32[] memory out) {
    out = new bytes32[](xs.length);
    for (uint256 i; i < xs.length; i++) {
      out[i] = bytes32(xs[i]);
    }
  }

  function setUp() public {
    stateRoots = new FixtureStateRoots(address(this));
    deployCodeTo("AssociationSetGate.sol:AssociationSetGate", abi.encode(address(this), stateRoots), GATE_AT);
    gate = AssociationSetGate(GATE_AT);
    v2Registry = new LocalAspRegistry(POSTMAN);
    denyRegistry = new ExclusionRootRegistry(address(this));
    address impl = address(new Entrypoint());
    v1Entrypoint = Entrypoint(
      payable(address(new ERC1967Proxy(impl, abi.encodeCall(Entrypoint.initialize, (address(this), POSTMAN)))))
    );
    ppVerifier = new HowlPpMemberVerifier();
    denyVerifier = new HowlExclusionVerifier();
    ppOnlyVerifier = new PpMemberVerifier();
    howlOnlyVerifier = new HowlMemberVerifier();
    gate.registerSet(
      SET_V1,
      AssociationSetGate.SetConfig(
        AssociationSetGate.Kind.PpLabel,
        1,
        new PrivacyPoolsV1AspSource(IPrivacyPoolsV1Entrypoint(address(v1Entrypoint))),
        IHonkVerifier(address(ppVerifier))
      )
    );
    gate.registerSet(
      SET_V2,
      AssociationSetGate.SetConfig(
        AssociationSetGate.Kind.PpLabel,
        2,
        new PrivacyPoolsV2AspSource(IPrivacyPoolsV2AspRegistry(address(v2Registry))),
        IHonkVerifier(address(ppVerifier))
      )
    );
    gate.registerSet(
      SET_DENY,
      AssociationSetGate.SetConfig(
        AssociationSetGate.Kind.HowlExclusion, 0, denyRegistry, IHonkVerifier(address(denyVerifier))
      )
    );
  }

  function _publishV2(uint256 root) internal {
    vm.prank(POSTMAN);
    v2Registry.updateASPRoot(root, "cid");
  }

  function _publishV1(uint256 root) internal {
    vm.prank(POSTMAN);
    v1Entrypoint.updateRoot(root, "bafybeigdyrzt5sfp7udm7hu76uh7y26nf3efuylqabf3oclgtqy55fbzdi");
  }

  function _check(bytes32 setId, Fixture memory f, uint256 setRootIndex) internal view returns (uint256 used) {
    uint256 ctxIndex = f.publics.length - 2;
    uint256 g = gasleft();
    gate.verifyMembership(setId, f.publics[0], f.publics[setRootIndex], f.publics[ctxIndex], f.publics[ctxIndex + 1], f.proof);
    used = g - gasleft();
  }

  // ---- direct verifier gas, one test per proof so every verifier account is cold ------------------------------

  function _verifyGas(IHonkVerifier verifier, string memory name) internal {
    Fixture memory f = _fixture(name);
    bytes32[] memory pubs = _b32(f.publics);
    uint256 g = gasleft();
    bool ok = verifier.verify(f.proof, pubs);
    uint256 used = g - gasleft();
    assertTrue(ok);
    console2.log(string.concat("verify gas ", name), used, f.proof.length);
  }

  function test_verifierGas_ppMember() public {
    _verifyGas(IHonkVerifier(address(ppOnlyVerifier)), "pp_member_v2");
  }

  function test_verifierGas_howlMember() public {
    _verifyGas(IHonkVerifier(address(howlOnlyVerifier)), "howl_member");
  }

  function test_verifierGas_howlPpMemberV2() public {
    _verifyGas(IHonkVerifier(address(ppVerifier)), "howl_pp_member_v2");
  }

  function test_verifierGas_howlPpMemberV1() public {
    _verifyGas(IHonkVerifier(address(ppVerifier)), "howl_pp_member_v1");
  }

  function test_verifierGas_howlExclusion() public {
    _verifyGas(IHonkVerifier(address(denyVerifier)), "howl_exclusion");
  }

  // ---- the gate, through each source --------------------------------------------------------------------------

  function test_gate_v2Label() public {
    Fixture memory f = _fixture("howl_pp_member_v2");
    stateRoots.record(f.publics[0]);
    _publishV2(f.publics[1]);
    console2.log("gate gas howl_pp_member v2 source", _check(SET_V2, f, 1));
  }

  function test_gate_v1Label_realEntrypoint() public {
    Fixture memory f = _fixture("howl_pp_member_v1");
    stateRoots.record(f.publics[0]);
    _publishV1(f.publics[1]);
    console2.log("gate gas howl_pp_member v1 source", _check(SET_V1, f, 1));
  }

  function test_gate_exclusion() public {
    Fixture memory f = _fixture("howl_exclusion");
    stateRoots.record(f.publics[0]);
    denyRegistry.publish(f.publics[1], bytes32(0));
    console2.log("gate gas howl_exclusion", _check(SET_DENY, f, 1));
  }

  // ---- attest binds the proof to the caller --------------------------------------------------------------------

  function test_attest_bindsCaller() public {
    Fixture memory f = _fixture("howl_exclusion_attest");
    assertEq(gate.contextFor(ATTESTER), f.publics[2]);
    stateRoots.record(f.publics[0]);
    denyRegistry.publish(f.publics[1], bytes32(0));
    vm.prank(ATTESTER);
    gate.attest(SET_DENY, f.publics[0], f.publics[1], f.publics[3], f.proof);
    assertEq(gate.attestedRoot(f.publics[3], SET_DENY), f.publics[1]);
  }

  function test_refuses_attestFromOtherCaller() public {
    Fixture memory f = _fixture("howl_exclusion_attest");
    stateRoots.record(f.publics[0]);
    denyRegistry.publish(f.publics[1], bytes32(0));
    vm.prank(address(0xBAD));
    vm.expectRevert(AssociationSetGate.ProofRejected.selector);
    gate.attest(SET_DENY, f.publics[0], f.publics[1], f.publics[3], f.proof);
    assertEq(gate.attestedRoot(f.publics[3], SET_DENY), 0);
  }

  // ---- fail-closed cases --------------------------------------------------------------------------------------

  function test_refuses_staleAspRoot() public {
    Fixture memory f = _fixture("howl_pp_member_v2");
    stateRoots.record(f.publics[0]);
    _publishV2(f.publics[1]);
    _publishV2(f.publics[1] + 1);
    vm.expectRevert(AssociationSetGate.SetRootNotAccepted.selector);
    this.checkExternal(SET_V2, f);
  }

  function test_refuses_staleExclusionRoot() public {
    Fixture memory f = _fixture("howl_exclusion");
    stateRoots.record(f.publics[0]);
    denyRegistry.publish(f.publics[1], bytes32(0));
    denyRegistry.publish(f.publics[1] + 1, bytes32(0));
    vm.expectRevert(AssociationSetGate.SetRootNotAccepted.selector);
    this.checkExternal(SET_DENY, f);
  }

  function test_refuses_emptyV1Entrypoint() public {
    Fixture memory f = _fixture("howl_pp_member_v1");
    stateRoots.record(f.publics[0]);
    vm.expectRevert(AssociationSetGate.SetRootNotAccepted.selector);
    this.checkExternal(SET_V1, f);
  }

  function test_refuses_v1ProofUnderV2Set() public {
    // The v1 proof's leaf_rule public input is 1; the v2 set feeds 2, so the verifier refuses.
    Fixture memory f = _fixture("howl_pp_member_v1");
    stateRoots.record(f.publics[0]);
    _publishV2(f.publics[1]);
    vm.expectRevert(AssociationSetGate.ProofRejected.selector);
    this.checkExternal(SET_V2, f);
  }

  function test_refuses_unknownStateRoot() public {
    Fixture memory f = _fixture("howl_pp_member_v2");
    _publishV2(f.publics[1]);
    vm.expectRevert(AssociationSetGate.StateRootUnknown.selector);
    this.checkExternal(SET_V2, f);
  }

  function test_refuses_tamperedProof() public {
    Fixture memory f = _fixture("howl_pp_member_v2");
    stateRoots.record(f.publics[0]);
    _publishV2(f.publics[1]);
    f.proof[100] ^= 0x01;
    vm.expectRevert(AssociationSetGate.ProofRejected.selector);
    this.checkExternal(SET_V2, f);
  }

  function test_refuses_otherContext() public {
    Fixture memory f = _fixture("howl_exclusion");
    stateRoots.record(f.publics[0]);
    denyRegistry.publish(f.publics[1], bytes32(0));
    f.publics[2] += 1;
    vm.expectRevert(AssociationSetGate.ProofRejected.selector);
    this.checkExternal(SET_DENY, f);
  }

  function test_refuses_inputOutOfField() public {
    Fixture memory f = _fixture("howl_exclusion");
    stateRoots.record(f.publics[0] + R);
    denyRegistry.publish(f.publics[1], bytes32(0));
    f.publics[0] += R;
    vm.expectRevert(AssociationSetGate.InputOutOfField.selector);
    this.checkExternal(SET_DENY, f);
  }

  function test_refuses_unknownSet() public {
    Fixture memory f = _fixture("howl_exclusion");
    vm.expectRevert(AssociationSetGate.UnknownSet.selector);
    this.checkExternal(keccak256("nope"), f);
  }

  function test_registry_rules() public {
    vm.expectRevert(LocalAspRegistry.NotPostman.selector);
    v2Registry.updateASPRoot(1, "cid");
    vm.startPrank(POSTMAN);
    vm.expectRevert(LocalAspRegistry.EmptyRoot.selector);
    v2Registry.updateASPRoot(0, "cid");
    vm.expectRevert(LocalAspRegistry.RootOutOfField.selector);
    v2Registry.updateASPRoot(R, "cid");
    vm.expectRevert(LocalAspRegistry.EmptyCid.selector);
    v2Registry.updateASPRoot(1, "");
    vm.stopPrank();
    vm.expectRevert(LocalAspRegistry.NoRoot.selector);
    v2Registry.latestASPRoot();
    vm.expectRevert(AssociationSetGate.SetExists.selector);
    gate.registerSet(
      SET_V2,
      AssociationSetGate.SetConfig(AssociationSetGate.Kind.PpLabel, 2, denyRegistry, IHonkVerifier(address(1)))
    );
    vm.expectRevert(AssociationSetGate.BadSetConfig.selector);
    gate.registerSet(
      keccak256("bad"),
      AssociationSetGate.SetConfig(AssociationSetGate.Kind.PpLabel, 3, denyRegistry, IHonkVerifier(address(1)))
    );
  }

  function checkExternal(bytes32 setId, Fixture memory f) external view {
    _check(setId, f, 1);
  }
}
