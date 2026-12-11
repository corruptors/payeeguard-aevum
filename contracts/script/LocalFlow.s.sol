// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {PayeeGuard} from "../src/PayeeGuard.sol";
import {MockUSD8} from "../src/MockUSD8.sol";

/// @notice End-to-end demo flow against a local anvil (Shanghai):
///         deploy -> register name -> create invoice -> verify -> approve -> pay.
///         Uses anvil's well-known dev accounts #0 (merchant) and #1 (payer).
contract LocalFlow is Script {
    uint256 constant MERCHANT_KEY = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
    uint256 constant PAYER_KEY = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;

    function run() external {
        address merchant = vm.addr(MERCHANT_KEY);
        address payer = vm.addr(PAYER_KEY);

        vm.startBroadcast(MERCHANT_KEY);
        MockUSD8 token = new MockUSD8();
        PayeeGuard guard = new PayeeGuard(address(token));
        token.mint(payer, 100e6);
        guard.registerPayee("kopi-nusantara");
        bytes32 invoiceId = guard.createInvoice(
            "kopi-nusantara", 25e6, uint64(block.timestamp + 1 days), keccak256("INV-001"), keccak256("demo-salt")
        );
        vm.stopBroadcast();

        (bool matches, address actual) = guard.verifyPayee("kopi-nusantara", merchant);
        console.log("MockUSD8:", address(token));
        console.log("PayeeGuard:", address(guard));
        console.log("InvoiceId:");
        console.logBytes32(invoiceId);
        console.log("VerifyPayee matches:", matches);
        console.log("Payee resolves to:", actual);

        vm.startBroadcast(PAYER_KEY);
        token.approve(address(guard), 25e6);
        guard.payInvoice(invoiceId, "kopi-nusantara");
        vm.stopBroadcast();

        console.log("Merchant balance (tUSD8 units):", token.balanceOf(merchant));
        console.log("Guard balance (must be 0):", token.balanceOf(address(guard)));
        console.log("Invoice status (2=Paid):", uint8(guard.getInvoice(invoiceId).status));
    }
}
