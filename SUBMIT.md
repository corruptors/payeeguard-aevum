# SUBMIT — DoraHacks BUIDL copy (Aevum Builder Challenge #1)

Deadline: **Fri 2026-12-11 15:00 WIB (08:00 UTC)** — dorahacks.io/hackathon/qday
Builder: **Damai Darmawan** (solo)
Tracks: **Confirmation of Payee + Invoice Payments**

## Project name
PayeeGuard

## One-liner
Confirmation-of-payee invoices for tUSD8 on Aevum: pay a human name, not a
raw address — wrong name, wrong amount, double-pay, or expired invoice all
revert on-chain.

## Description

### Problem
Stablecoin payments fail silently in the worst way: one wrong character in
an address, a look-alike payee, or an underpaid invoice, and the money is
gone or the order is disputed. The Aevum starter kit's own Checkout example
documents the trap — anyone can pay any amount to any orderId, front-run an
order, and `isPaid` alone cannot be trusted. Merchants accepting tUSD8 need
the payment to prove *who* was paid, *exactly how much*, and *only once*.

### What PayeeGuard does
- A merchant registers a unique human payee name (e.g. `kopi-nusantara`)
  bound to their address. Name transfers are two-step (propose + accept), so
  a name can never be silently repointed to another wallet.
- The merchant creates an invoice: exact tUSD8 amount, single-use, expiry
  (≤90 days), and an unguessable invoice ID (salt + nonce) shared as a link.
- The payer sees a green/red confirmation-of-payee check in the UI before
  signing, and the contract re-checks at payment time: wrong or look-alike
  name, underpay by even 0.000001 tUSD8, double-pay, expired invoice, or a
  name that moved after the invoice was issued — all revert.
- Funds go directly payer → merchant (non-custodial; contract balance stays
  0). Merchants can cancel unpaid invoices. EIP-2612 permit enables one-tx
  pay. Events: PayeeRegistered / InvoiceCreated / InvoicePaid /
  InvoiceCancelled. Reentrancy lock + checks-effects-interactions throughout.

### Architecture
- `contracts/src/PayeeGuard.sol` — name registry + invoice engine (261
  lines, 5,019 B runtime), Shanghai EVM, solc 0.8.24.
- `web/index.html` — static demo UI (ethers v6): merchant register/invoice
  flow, payer confirmation check, share links, explorer receipts.
- tUSD8 (`0x456569838f1d43009A91ebA4263147Afd7233483`, 6 decimals) via
  approve + transferFrom, or EIP-2612 permit.
- Built on the official Aevum starter kit (MIT, credited in README) —
  replacing its Checkout pattern with the guarded flow above.

### Core workflows
1. Merchant: register payee name → create invoice → share payment link.
2. Payer: open link → confirm the payee name matches (UI + on-chain
   `verifyPayee`) → approve/permit → pay exact amount → explorer receipt.
3. Merchant: invoice flips to Paid on-chain; amount and payer are provable
   from the InvoicePaid event — no trusting screenshots or `isPaid` flags.

### Technologies
Solidity 0.8.24, Foundry (16/16 tests PASS), Aevum Testnet (chain 44005,
Shanghai EVM, legacy txs), tUSD8 (EIP-2612/EIP-3009), ethers v6, static
HTML/JS demo hosted on GitHub Pages.

## Links & evidence
- GitHub repo (public): https://github.com/corruptors/payeeguard-aevum
- Live demo: https://corruptors.github.io/payeeguard-aevum/
  (redirects to web/index.html; default contract pre-filled)
- PayeeGuard contract (Aevum testnet):
  `0xf9bfc72a64c6e4ed529edb300568d80e5d35e1cf`
  https://explorer-test.qday.info/address/0xf9bfc72a64c6e4ed529edb300568d80e5d35e1cf
- Exact deployed source commit: `eb5fd06` (docs/evidence: `621320c`,
  `b7b8fb8`)
- Deploy tx: `0x8b47f243f9f7882aa360334f777582e4156dc5659915143a1bb1e54704589b5e`
  (block 5378451)
- End-to-end flow on testnet (all status 0x1):
  - registerPayee("kopi-nusantara"):
    `0xeccb74afa3ab80c00d43f9a00c0dc0283f19ce4ec96d760e26178b42d3857e83`
  - createInvoice 1 tUSD8:
    `0x9539e4c9db1269fc1aab6859940edf187952c652a3ba2af635530b46f744cd6a`
    (invoiceId `0xe5cc77eaeb18da151bab8b1e92234993a27244dd18cfe5d360f3818cf632a0b4`)
  - approve: `0xb54577a8ed8464ad93c40d11884005f9f35ae23e648f693c62d8f26a1f837ecf`
  - payInvoice: `0x4700145e1b839169161c8a074d7d2c9e2cfede207e6dd5d74c03c4fa70d4190b`
  - Result: invoice Paid, guard balance 0 (non-custodial). Note: merchant =
    payer in this run (only faucet-funded wallet); stated in README.
- Tests: `cd contracts && forge test` → 16/16 PASS (happy path, underpay
  trick, double-pay, wrong/look-alike name, expiry, cancel auth, two-step
  transfer, pay-after-name-moved, permit, id uniqueness, …).

## Demo video
Requirement not verified from public pages. A 3-minute demo script is ready
in `DEMO.md`; record from it if the BUIDL form asks for a video. Top-5
finalists present live (3–5 min walkthrough).

## Owner steps left (before 15:00 WIB today)
1. Sign in to DoraHacks (browser session was signed out at last check).
2. Create BUIDL for Aevum Builder Challenge #1; paste name/one-liner/
   description above; select tracks Confirmation of Payee + Invoice
   Payments; add repo + demo + contract/explorer links.
3. Record/upload demo video from DEMO.md if the form requires it.
4. Submit and screenshot the receipt.
