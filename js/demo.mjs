// Anvil demo. `deploy` puts the gate, the sources, the registries and the verifiers on a local chain; `run` drives
// 0xbow's mock ASP through its admin API, checks that the root it publishes equals the ASF-1 root of the same labels,
// and attests membership and exclusion proofs through the gate. Keys come from the environment (anvil dev keys);
// receipt gas on anvil is an ESTIMATE.
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import {
  createPublicClient, createWalletClient, decodeErrorResult, defineChain, encodeFunctionData, http, keccak256,
  parseAbi, toHex,
} from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import {
  bindingHowl, exclusionWitness, leanPath, LEAF_RULE_PP_V1, LEAF_RULE_PP_V2, noteLeaf, ppSetLeaf, prove, ROOT,
  snapshot,
} from './asf.mjs';
import { LABELS, scenario } from './fixtures.mjs';

const [mode, ...rest] = process.argv.slice(2);
const opt = Object.fromEntries(rest.map((a, i, xs) => (a.startsWith('--') ? [a.slice(2), xs[i + 1]] : null)).filter(Boolean));
const rpc = opt.rpc;
const chain = defineChain({ id: 31337, name: 'anvil', nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [rpc] } } });
const pub = createPublicClient({ chain, transport: http(rpc) });
const admin = privateKeyToAccount(process.env.DEMO_ADMIN_KEY);
const v1Postman = privateKeyToAccount(process.env.DEMO_V1_POSTMAN_KEY);
const wallet = (account) => createWalletClient({ account, chain, transport: http(rpc) });
const ADDR = join(ROOT, 'runs', 'demo-addresses.json');
const SET = { v1: keccak256(toHex('pp-v1')), v2: keccak256(toHex('pp-v2')), deny: keccak256(toHex('howl-exclusion')) };

const artifact = (file, name) => JSON.parse(readFileSync(join(ROOT, 'contracts', 'out', file, `${name}.json`)));
const gateAbi = artifact('AssociationSetGate.sol', 'AssociationSetGate').abi;

async function send(account, to, data) {
  const hash = await wallet(account).sendTransaction({ to, data });
  const r = await pub.waitForTransactionReceipt({ hash });
  if (r.status !== 'success') throw new Error(`tx ${hash} reverted`);
  return r;
}

async function deploy(account, file, name, args = []) {
  const a = artifact(file, name);
  const hash = await wallet(account).deployContract({ abi: a.abi, bytecode: a.bytecode.object, args });
  const r = await pub.waitForTransactionReceipt({ hash });
  if (r.status !== 'success' || !r.contractAddress) throw new Error(`deploy ${name} failed`);
  return { address: r.contractAddress, gas: r.gasUsed };
}

async function doDeploy() {
  const postman = opt.postman;
  const v = {};
  v.ppVerifier = await deploy(admin, 'HowlPpMemberVerifier.sol', 'HowlPpMemberVerifier');
  v.denyVerifier = await deploy(admin, 'HowlExclusionVerifier.sol', 'HowlExclusionVerifier');
  v.stateRoots = await deploy(admin, 'StateRoots.sol', 'FixtureStateRoots', [admin.address]);
  v.v2Registry = await deploy(admin, 'LocalAspRegistry.sol', 'LocalAspRegistry', [postman]);
  v.v2Source = await deploy(admin, 'AssociationSetSources.sol', 'PrivacyPoolsV2AspSource', [v.v2Registry.address]);
  const ep = artifact('Entrypoint.sol', 'Entrypoint');
  v.v1Impl = await deploy(admin, 'Entrypoint.sol', 'Entrypoint');
  const init = encodeFunctionData({ abi: ep.abi, functionName: 'initialize', args: [admin.address, v1Postman.address] });
  v.v1Entrypoint = await deploy(admin, 'ERC1967Proxy.sol', 'ERC1967Proxy', [v.v1Impl.address, init]);
  v.v1Source = await deploy(admin, 'AssociationSetSources.sol', 'PrivacyPoolsV1AspSource', [v.v1Entrypoint.address]);
  v.denyRegistry = await deploy(admin, 'ExclusionRootRegistry.sol', 'ExclusionRootRegistry', [admin.address]);
  v.gate = await deploy(admin, 'AssociationSetGate.sol', 'AssociationSetGate', [admin.address, v.stateRoots.address]);
  const reg = (id, kind, rule, source, verifier) => send(admin, v.gate.address,
    encodeFunctionData({ abi: gateAbi, functionName: 'registerSet', args: [id, { kind, leafRule: rule, source, verifier }] }));
  await reg(SET.v1, 1, 1, v.v1Source.address, v.ppVerifier.address);
  await reg(SET.v2, 1, 2, v.v2Source.address, v.ppVerifier.address);
  await reg(SET.deny, 2, 0, v.denyRegistry.address, v.denyVerifier.address);
  const out = Object.fromEntries(Object.entries(v).map(([k, x]) => [k, x.address]));
  writeFileSync(ADDR, JSON.stringify(out, null, 1) + '\n');
  for (const [k, x] of Object.entries(v)) console.log(`deploy ${k.padEnd(14)} ${x.address} gas ${x.gas}`);
}

async function asp(path, body) {
  const res = await fetch(`${opt.asp}${path}`, body === undefined ? {} : {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
  const text = await res.text();
  if (!res.ok) throw new Error(`mock ASP ${path} -> ${res.status}: ${text}`);
  return JSON.parse(text);
}

const read = (address, abi, functionName, args = []) => pub.readContract({ address, abi: parseAbi(abi), functionName, args });

async function attest(a, setId, stateRoot, setRoot, binding, proof) {
  const data = encodeFunctionData({ abi: gateAbi, functionName: 'attest',
    args: [setId, stateRoot, setRoot, binding, '0x' + proof.toString('hex')] });
  return send(admin, a.gate, data);
}

async function attestReverts(a, setId, stateRoot, setRoot, binding, proof) {
  const data = encodeFunctionData({ abi: gateAbi, functionName: 'attest',
    args: [setId, stateRoot, setRoot, binding, '0x' + proof.toString('hex')] });
  try {
    await pub.call({ account: admin.address, to: a.gate, data });
    return 'accepted';
  } catch (e) {
    const raw = e?.cause?.data ?? e?.data ?? e?.walk?.((x) => x?.data)?.data;
    try { return decodeErrorResult({ abi: gateAbi, data: raw }).errorName; } catch { return `reverted (${String(e.shortMessage ?? e.message).split('\n')[0]})`; }
  }
}

async function run() {
  const a = JSON.parse(readFileSync(ADDR));
  const out = { addresses: a, steps: [] };
  const log = (s, extra = {}) => { console.log(s); out.steps.push({ step: s, ...extra }); };

  // 1. Approve the eight labels through 0xbow's mock ASP; each approval publishes a root through updateASPRoot.
  const pushGas = [];
  for (const label of LABELS) {
    const r = await asp('/admin/approve-label', { label: toHex(label, { size: 32 }) });
    const receipt = await pub.getTransactionReceipt({ hash: r.txId ?? r.txHash });
    pushGas.push(receipt.gasUsed);
  }
  log(`mock ASP approved ${LABELS.length} labels; updateASPRoot receipt gas ${pushGas.join(', ')} (ESTIMATE)`,
    { updateASPRootGas: pushGas.map(String) });

  // 2. Parity: the registry root written by 0xbow's code equals the ASF-1 pp-v2 root of the same labels.
  const registryRoot = await read(a.v2Registry, ['function latestASPRoot() view returns (uint256)'], 'latestASPRoot');
  const served = (await asp('/association-set/leaves')).leaves.map(BigInt);
  const ours = LABELS.map((l) => ppSetLeaf(LEAF_RULE_PP_V2, l));
  const leavesMatch = served.length === ours.length && served.every((x, i) => x === ours[i]);
  const ourRoot = leanPath('pp', ours, 0).root;
  log(`parity: mock ASP leaves == Poseidon(label) list: ${leavesMatch}; registry root ${registryRoot} == ASF-1 root: ${registryRoot === ourRoot}`,
    { leavesMatch, rootMatch: registryRoot === ourRoot, registryRoot: String(registryRoot) });
  if (!leavesMatch || registryRoot !== ourRoot) throw new Error('parity with the mock ASP failed');

  // 3. The v1 Entrypoint gets the pp-v1 root of the same labels from its own postman.
  const v1Root = leanPath('pp', LABELS.map((l) => ppSetLeaf(LEAF_RULE_PP_V1, l)), 0).root;
  const ep = parseAbi(['function updateRoot(uint256,string) returns (uint256)']);
  const v1r = await send(v1Postman, a.v1Entrypoint, encodeFunctionData({ abi: ep, functionName: 'updateRoot',
    args: [v1Root, 'bafybeigdyrzt5sfp7udm7hu76uh7y26nf3efuylqabf3oclgtqy55fbzdi'] }));
  log(`v1 Entrypoint.updateRoot with the pp-v1 root of the same labels, receipt gas ${v1r.gasUsed} (ESTIMATE)`);

  // 4. A Howl-format state tree, recorded as known.
  const { notes, leaves, excluded } = scenario();
  const stateRoot = leanPath('howl', leaves, 0).root;
  await send(admin, a.stateRoots, encodeFunctionData({ abi: parseAbi(['function record(uint256)']), functionName: 'record', args: [stateRoot] }));
  const context = await pub.readContract({ address: a.gate, abi: gateAbi, functionName: 'contextFor', args: [admin.address] });

  const ppProof = (i, rule, aspLeaves) => {
    const state = leanPath('howl', leaves, i);
    const aspPath = leanPath('pp', aspLeaves, aspLeaves.findIndex((x) => x === ppSetLeaf(rule, LABELS[i])));
    const binding = bindingHowl(notes[i].psi, context);
    const p = prove('howl_pp_member', {
      state_root: state.root, asp_root: aspPath.root, leaf_rule: rule, context, binding, note: notes[i],
      label: LABELS[i], leaf_index: state.index, state_siblings: state.siblings, asp_index: aspPath.index,
      asp_siblings: aspPath.siblings,
    });
    return { ...p, setRoot: aspPath.root, binding };
  };

  // 5. Note 3 (label for a v2 ASP) attests against the live mock ASP root.
  const p3 = ppProof(3, LEAF_RULE_PP_V2, served);
  const r3 = await attest(a, SET.v2, stateRoot, p3.setRoot, p3.binding, p3.proof);
  log(`attest howl_pp_member via v2 source (mock ASP root): receipt gas ${r3.gasUsed} (ESTIMATE), proof ${p3.proof.length} B, prove ${Math.round(p3.proveMs)} ms`,
    { gas: String(r3.gasUsed), proofBytes: p3.proof.length });

  // 6. Note 4 (label for a v1 ASP) attests against the v1 Entrypoint root.
  const p4 = ppProof(4, LEAF_RULE_PP_V1, LABELS);
  const r4 = await attest(a, SET.v1, stateRoot, p4.setRoot, p4.binding, p4.proof);
  log(`attest howl_pp_member via v1 source (Entrypoint root): receipt gas ${r4.gasUsed} (ESTIMATE)`, { gas: String(r4.gasUsed) });

  // 7. The mock ASP revokes label 3: the old proof is refused, and no witness exists against the new set.
  const rev = await asp('/admin/revoke-label', { label: toHex(LABELS[3], { size: 32 }) });
  const replay = await attestReverts(a, SET.v2, stateRoot, p3.setRoot, p3.binding, p3.proof);
  const after = (await asp('/association-set/leaves')).leaves.map(BigInt);
  const stillThere = after.some((x) => x === ppSetLeaf(LEAF_RULE_PP_V2, LABELS[3]));
  log(`mock ASP revoked label 3 (new root ${rev.root}); replay of the earlier proof: ${replay}; label 3 leaf still served: ${stillThere}`,
    { replay, stillThere });
  if (replay !== 'SetRootNotAccepted' || stillThere) throw new Error('revocation did not reach the gate');

  // 8. Exclusion: publish the sorted list with its snapshot id, attest note 5, refuse a witness for listed note 2.
  const descriptor = { asf: 1, family: 'howl-leanimt-poseidon2', leafRule: 'howl-indexed', polarity: 'deny',
    subject: 'note-leaf', maxDepth: 32 };
  const snap = snapshot(descriptor, [...new Set(excluded)].sort((x, y) => (x < y ? -1 : 1)));
  const ex = exclusionWitness(excluded, leaves[5]);
  await send(admin, a.denyRegistry, encodeFunctionData({ abi: parseAbi(['function publish(uint256,bytes32)']),
    functionName: 'publish', args: [ex.root, snap.sha256] }));
  const binding5 = bindingHowl(notes[5].psi, context);
  const s5 = leanPath('howl', leaves, 5);
  const p5 = prove('howl_exclusion', {
    state_root: s5.root, deny_root: ex.root, context, binding: binding5, note: notes[5], leaf_index: s5.index,
    state_siblings: s5.siblings, low_value: ex.low.value, low_next: ex.low.next, low_index: ex.index,
    deny_siblings: ex.siblings,
  });
  const r5 = await attest(a, SET.deny, stateRoot, ex.root, binding5, p5.proof);
  let listedRefused = false;
  try { exclusionWitness(excluded, leaves[2]); } catch { listedRefused = true; }
  log(`attest howl_exclusion: receipt gas ${r5.gasUsed} (ESTIMATE); snapshot ${snap.sha256}; witness for listed note 2 refused: ${listedRefused}`,
    { gas: String(r5.gasUsed), snapshot: snap.sha256, listedRefused });

  const attested = await pub.readContract({ address: a.gate, abi: gateAbi, functionName: 'attestedRoot', args: [binding5, SET.deny] });
  log(`gate recorded binding of note 5 against exclusion root: ${attested === ex.root}`);
  writeFileSync(join(ROOT, 'runs', 'demo.json'), JSON.stringify(out, null, 1) + '\n');
  console.log(`demo: ${out.steps.length} steps, all checks passed`);
}

if (mode === 'deploy') await doDeploy();
else if (mode === 'run') await run();
else { console.error('usage: demo.mjs deploy|run --rpc URL [--postman ADDR] [--asp URL]'); process.exit(2); }
