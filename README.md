# PayeeGuard — Confirmation-of-Payee invoices on Aevum

**Pay the right person, the exact amount, every time.**

PayeeGuard is a stablecoin payment flow for the **Aevum Builder Challenge #1**
(track: *Confirmation of Payee* + *Invoice Payments*). A merchant binds a
human-readable payee name to their address and issues exact-amount invoices
against that name. Before signing, the payer's wallet confirms **who** they
are paying; the contract re-checks that confirmation at payment time and
enforces the exact amount, single use and expiry. Funds move payer → merchant
directly — the contract never custodies tokens.

## The problem

Stablecoin payments fail in boring, expensive ways:

- **Wrong address.** A copied address is 42 hex characters nobody can verify
  by eye. One swapped character or a look-alike address from clipboard
  malware and the money is gone — irreversibly.
- **Wrong amount.** Plain checkout contracts let the payer choose the amount,
  so an invoice can be "marked paid" for 0.000001 tUSD8, or front-run by a
  stranger paying a dust amount first.
- **Silent re-pointing.** If a payment name/handle can be transferred or
  re-registered quietly, yesterday's trusted name can pay someone else today.

Banks solved the first one with *Confirmation of Payee*: check the name
matches the account before the money moves. PayeeGuard brings that check
on-chain, and closes the other two holes in the same contract.

## How it works

```mermaid
sequenceDiagram
    participant M as Merchant
    participant G as PayeeGuard (Aevum)
    participant P as Payer wallet
    M->>G: registerPayee("kopi-nusantara")
    Note over G: name bound to merchant address (unique, first-come)
    M->>G: createInvoice(name, 25 tUSD8, expiry, memoHash, salt)
    G-->>M: invoiceId (unguessable: salt + nonce)
    M->>P: payment link ?invoice=…&name=kopi-nusantara
    P->>G: verifyPayee("kopi-nusantara", merchant) + getInvoice(id)
    Note over P: UI shows ✓ Payee confirmed / ✕ Do not pay
    P->>G: payInvoice(id, "kopi-nusantara")
    Note over G: re-checks name, exact amount, expiry, single-use
    G->>M: 25 tUSD8 (transferFrom, non-custodial)
    G-->>P: InvoicePaid event = receipt
```

### Safety properties (each covered by a test)

| Property | Mechanism |
|---|---|
| Payee confirmation | `verifyPayee(name, expected)` before signing; `payInvoice` reverts on name mismatch |
| Exact amount only | Amount lives in the invoice, never chosen by the payer — underpayment/front-running is impossible |
| No silent re-pointing | Name transfers are two-step (propose + accept by the new key); paying an invoice after its name moved reverts (`PayeeChanged`) |
| Unguessable invoices | `invoiceId = keccak(chainId, contract, merchant, name, amount, expiry, memo, salt, nonce)` |
| Single-use + expiry | Status machine `Open → Paid / Cancelled`; TTL capped at 90 days |
| Non-custodial | `transferFrom(payer, merchant)`; contract balance stays 0 |
| One-tx payment | `payInvoiceWithPermit` uses tUSD8's EIP-2612 permit |
| Reentrancy-safe | Checks-effects-interactions + reentrancy lock; SafeERC20-style transfer check |

## Aevum integration

| | |
|---|---|
| Network | QDay Aevum Testnet, chain **44005**, Shanghai EVM, legacy txs |
| RPC | `https://rpc-test.qday.info` |
| Explorer | https://explorer-test.qday.info |
| tUSD8 | `0x456569838f1d43009A91ebA4263147Afd7233483` (6 decimals, EIP-2612 + EIP-3009) |
| PayeeGuard | _filled in after testnet deploy — see [ENTRY.md](ENTRY.md)_ |
| Demo txs | _register / create / pay hashes recorded in ENTRY.md after deploy_ |

## Run it

Prerequisites: [Foundry](https://book.getfoundry.sh) (`foundryup`), any static
file server for the UI.

```bash
# Contracts: build + test (Shanghai EVM, solc 0.8.24)
cd contracts
forge install foundry-rs/forge-std   # if lib/ is empty
forge test -vv            # 16 tests

# Full end-to-end flow on a local Shanghai anvil
anvil --hardfork shanghai --port 8556 &
forge script script/LocalFlow.s.sol --rpc-url http://127.0.0.1:8556 --legacy --broadcast

# Deploy to Aevum testnet (needs a funded test wallet: tQDAY + tUSD8)
TUSD8=0x456569838f1d43009A91ebA4263147Afd7233483 \
  forge script script/Deploy.s.sol \
  --rpc-url https://rpc-test.qday.info --legacy --broadcast \
  --private-key $DEPLOYER_KEY

# Demo UI (static, no build step)
cd ../web && python3 -m http.server 8080
# open http://localhost:8080/?contract=<PayeeGuard address>
```

The UI connects an EIP-1193 wallet, adds chain 44005 if needed, and walks
through register → create invoice → share link → verify payee → pay exact
amount → explorer receipt.

## Repository layout

```
contracts/src/PayeeGuard.sol    the product contract
contracts/src/MockUSD8.sol      local tUSD8 stand-in (6 dp + EIP-2612) for tests
contracts/test/PayeeGuard.t.sol 16 Foundry tests
contracts/script/Deploy.s.sol   testnet / local deployment
contracts/script/LocalFlow.s.sol end-to-end demo flow on anvil
web/index.html                  single-page demo UI (ethers v6 via CDN)
DEMO.md                         3-minute demo script
ENTRY.md                        build log, measurements, deployment record
```

## Tech

Solidity 0.8.24 (Shanghai), Foundry, ethers v6, vanilla HTML/CSS/JS.
No custodial backend, no off-chain database — the contract is the source of
truth for names, invoices and receipts.

## Credit & license

Built during the Aevum Builder Challenge #1 build window. Network parameters,
faucet guidance and the checkout threat model (anyone-can-pay-any-amount)
come from the official [aevum-starter-kit](https://github.com/qday-io/aevum-starter-kit)
(MIT), used as reference/boilerplate guidance; PayeeGuard's contract, tests
and UI are original work for this challenge.

MIT — see [LICENSE](LICENSE).
