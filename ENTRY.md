# ENTRY — Aevum Builder Challenge #1 (PayeeGuard)

Owner go: "Gas sprint Aevum" 2026-12-11 07:34 WIB. Deadline **2026-12-11
15:00 WIB (08:00 UTC)**, DoraHacks dorahacks.io/hackathon/qday. Pool $1,500
USDT ($800/$500/$200), solo, $0. Judging 12–14 Dec, Demo Day top-5 (live
page: 14 Dec; winners 15 Dec 14:00 HKT).

## Rules (verified live 07:35 WIB: qday.io/builder-challenge + starter-kit docs + DoraHacks)
- One complete tUSD8 payment flow on Aevum testnet (chain 44005, RPC
  https://rpc-test.qday.info, explorer explorer-test.qday.info, Shanghai
  EVM, legacy txs). tUSD8 0x456569838f1d43009A91ebA4263147Afd7233483, 6dp,
  EIP-2612/EIP-3009, domain name "tUSD8" version "2".
- Deliverables: public GitHub repo; Aevum integration evidence (addresses,
  explorer links, tx hashes, exact deployed commit); live deployment/demo;
  documentation (problem/architecture/workflows/tech); top-5 live demo.
- Judging: UX 15, demo clarity 10, docs 10, innovation 20, technical/
  integration 15, utility 15, safety/trust/controls 15.
- Starter kit (MIT) allowed as boilerplate with credit. Its Checkout.sol
  flaw (anyone pays any amount, front-run/underpay) is explicitly warned
  about in the kit docs — PayeeGuard fixes exactly that.

## Champion vs challenger
- Champion (typical entry): starter-kit Checkout clone — pay(orderId, amount)
  with payer-chosen amount, no payee confirmation.
- Challenger: PayeeGuard — confirmation-of-payee name registry (two-step
  transfers) + exact-amount, single-use, expiry-bound, unguessable invoices,
  non-custodial, permit one-tx pay. Safety (15) + innovation (20) weighted.

## Built (2026-12-11 morning)
- `contracts/src/PayeeGuard.sol` (5,019 B runtime), `MockUSD8.sol` (test stand-in)
- `contracts/test/PayeeGuard.t.sol` — **16/16 PASS** (forge 1.9.0, solc
  0.8.24, evm_version=shanghai): register/verify, name taken/invalid,
  owner-only create, validation, happy path non-custodial, underpay trick
  reverts, double-pay, wrong/look-alike name, expiry, cancel auth,
  two-step transfer, pay-after-name-moved reverts, permit one-tx,
  unknown invoice, id uniqueness.
- `web/index.html` — static demo UI (ethers v6 CDN), merchant + payer flows,
  green/red confirmation-of-payee check, share links, explorer receipts.
  Served locally: HTTP 200, 13,955 B. No headless browser on VM → no
  screenshot yet (owner sample = open the file / local server).
- `README.md` (mermaid flow, safety table, run/deploy instructions),
  `DEMO.md` (3-min script), `LICENSE` (MIT, Damai Darmawan).

## Local end-to-end evidence (anvil --hardfork shanghai, legacy txs)
- MockUSD8 0x5FbDB2315678afecb367f032d93F642f64180aa3
- PayeeGuard 0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512 (deploy gas 1,162,758)
- registerPayee tx 0x5bb6dbd556272d3eed4ef201d49f6ad88ec1927aa63de0c0a941157d90ce2b30 (gas 47,435)
- createInvoice tx 0x5763a8dbdfe7f368fb06b2ae6aa51d45ad4f7a756eb6aa6f8494b0cea9dd70e8 (gas 185,143)
  invoiceId 0x863e316962f59354b97361e7b2d556fd83bbab68424850034d7fad230710362b
- verifyPayee → matches=true, resolves to merchant
- payInvoice tx 0x3756dda45c8014938e340adb2c133659de6772350f2789a37a3d6146fd6407fd (gas 78,460)
- Result: merchant +25,000,000 units (25 tUSD8), guard balance 0, status Paid.

## Testnet deploy — BLOCKED on faucet (owner action)
- Fresh testnet-only deployer: **0xf9F978D857EB2dF8656Cfa7824f587aa9dFc3346**
  (key in `.secrets/deployer.key`, 0600, gitignored, never printed).
  Balances verified via RPC: 0 tQDAY, 0 tUSD8. tUSD8 symbol() read OK.
- Web faucet (faucet.qday.info): 5 tQDAY/24h but requires bot check +
  recipient holds ~0.0001 ETH / 1 USDT / 1 USDC on Ethereum mainnet.
  Fresh deployer fails that check by design; not circumvented. It also
  gives no tUSD8.
- **Owner action (2 min): QDay Discord → #verify react ✅ → `/faucet` with
  address 0xf9F978D857EB2dF8656Cfa7824f587aa9dFc3346** → 1 tQDAY + 5 tUSD8.
  Then deploy + real register/create/pay flow runs in ~5 minutes:
  `TUSD8=0x4565…3483 forge script script/Deploy.s.sol --rpc-url
  https://rpc-test.qday.info --legacy --broadcast --private-key <key>`
  followed by register/create/approve/pay via cast; record addresses +
  tx hashes here and in README, set UI default contract.

## Repo / submission readiness
- `gh auth status`: logged in as **corruptors**, scopes gist/read:org/repo/
  workflow → public repo creation possible. NOT created/pushed (owner OK
  pending, per brief). Local git repo prepared; add forge-std as submodule
  (or rely on README `forge install` step) before push.
- Remaining for submit: (1) owner Discord faucet → testnet deploy + tx
  evidence; (2) owner OK → create public repo `payee-guard` + push;
  (3) host UI (GitHub Pages from repo works, static file) + set contract;
  (4) record demo video from DEMO.md if BUIDL form requires it;
  (5) DoraHacks BUIDL submit before 15:00 WIB (needs owner login —
  browser session was signed out at last check).
