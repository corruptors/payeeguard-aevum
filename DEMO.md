# PayeeGuard — 3-minute demo script

For the DoraHacks BUIDL video and, if selected, the Top-5 live Demo Day
(3–5 minute video call). Record at 1080p, wallet on Aevum testnet (44005).

## 0:00–0:30 — The problem
"Stablecoin payments fail three boring ways: wrong address, wrong amount, and
a payment name that quietly points somewhere else. Banks fixed the first with
Confirmation of Payee. PayeeGuard brings that check on-chain for tUSD8."

Show the landing page: name → invoice → confirm → pay.

## 0:30–1:15 — Merchant side
1. Connect wallet (Aevum testnet auto-added).
2. Register payee name `kopi-nusantara`. Show the explorer tx.
3. Create a 25.00 tUSD8 invoice, memo `INV-001`. Copy the payment link.
   Point out: exact amount, expiry, unguessable invoice id.

## 1:15–2:15 — Payer side (the moment that matters)
1. Open the payment link in a second wallet/profile.
2. Click **Verify payee** → green "✓ Payee confirmed: kopi-nusantara pays
   0x…". This is the confirmation-of-payee check, read from chain.
3. Tamper demo: change the name to `kopi-nusantaraa` → red "✕ Do not pay".
   Change it back.
4. Approve exact amount + pay. Show the receipt link on the explorer and
   the merchant balance +25 tUSD8. Contract balance stays 0 — non-custodial.

## 2:15–3:00 — Why it is safe / close
- Exact amount lives in the invoice: the 0.000001 "mark as paid" trick and
  front-running revert (test `test_underpayImpossibleAllowanceTooSmall`).
- Name transfers are two-step; paying after a name moved reverts.
- 16 Foundry tests, Shanghai EVM, legacy txs, EIP-2612 permit one-tx pay.
- "Pay the right person, the exact amount, every time — on Aevum."
