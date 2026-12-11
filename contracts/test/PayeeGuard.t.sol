// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {PayeeGuard} from "../src/PayeeGuard.sol";
import {MockUSD8} from "../src/MockUSD8.sol";

contract PayeeGuardTest is Test {
    MockUSD8 token;
    PayeeGuard guard;
    address merchant = makeAddr("merchant");
    address merchant2 = makeAddr("merchant2");
    address payer = makeAddr("payer");
    address attacker = makeAddr("attacker");
    uint256 payerKey = 0xB0B;
    uint64 expiry;

    function setUp() public {
        token = new MockUSD8();
        guard = new PayeeGuard(address(token));
        expiry = uint64(block.timestamp + 1 days);
        token.mint(payer, 1_000e6);
        token.mint(vm.addr(payerKey), 1_000e6);
        vm.prank(merchant);
        guard.registerPayee("kopi-nusantara");
    }

    function _invoice(uint256 amount) internal returns (bytes32 id) {
        vm.prank(merchant);
        id = guard.createInvoice("kopi-nusantara", amount, expiry, keccak256("INV-001"), keccak256("salt-1"));
    }

    function test_registerAndVerify() public view {
        (bool ok, address actual) = guard.verifyPayee("kopi-nusantara", merchant);
        assertTrue(ok);
        assertEq(actual, merchant);
        (bool bad,) = guard.verifyPayee("kopi-nusantara", attacker);
        assertFalse(bad);
        (bool none, address zero) = guard.verifyPayee("not-registered", merchant);
        assertFalse(none);
        assertEq(zero, address(0));
    }

    function test_registerTakenReverts() public {
        vm.prank(attacker);
        vm.expectRevert(PayeeGuard.NameTaken.selector);
        guard.registerPayee("kopi-nusantara");
    }

    function test_registerInvalidNameReverts() public {
        vm.expectRevert(PayeeGuard.InvalidName.selector);
        guard.registerPayee("ab");
    }

    function test_createInvoiceOnlyByOwner() public {
        vm.prank(attacker);
        vm.expectRevert(PayeeGuard.NotPayeeOwner.selector);
        guard.createInvoice("kopi-nusantara", 10e6, expiry, bytes32(0), bytes32(uint256(1)));
    }

    function test_createInvoiceValidation() public {
        vm.startPrank(merchant);
        vm.expectRevert(PayeeGuard.InvalidAmount.selector);
        guard.createInvoice("kopi-nusantara", 0, expiry, bytes32(0), bytes32(uint256(1)));
        vm.expectRevert(PayeeGuard.InvalidExpiry.selector);
        guard.createInvoice("kopi-nusantara", 10e6, uint64(block.timestamp), bytes32(0), bytes32(uint256(1)));
        vm.stopPrank();
    }

    function test_payHappyPathExactAmountNonCustodial() public {
        bytes32 id = _invoice(25e6);
        vm.startPrank(payer);
        token.approve(address(guard), 25e6);
        guard.payInvoice(id, "kopi-nusantara");
        vm.stopPrank();
        assertEq(token.balanceOf(merchant), 25e6);
        assertEq(token.balanceOf(address(guard)), 0, "contract must never custody funds");
        PayeeGuard.Invoice memory inv = guard.getInvoice(id);
        assertEq(uint8(inv.status), uint8(PayeeGuard.Status.Paid));
        assertEq(inv.payer, payer);
    }

    function test_underpayImpossibleAllowanceTooSmall() public {
        bytes32 id = _invoice(25e6);
        vm.startPrank(payer);
        token.approve(address(guard), 1); // the classic 0.000001 "mark paid" trick
        vm.expectRevert(PayeeGuard.TransferFailed.selector);
        guard.payInvoice(id, "kopi-nusantara");
        vm.stopPrank();
        assertEq(uint8(guard.getInvoice(id).status), uint8(PayeeGuard.Status.Open));
    }

    function test_doublePayReverts() public {
        bytes32 id = _invoice(25e6);
        vm.startPrank(payer);
        token.approve(address(guard), 100e6);
        guard.payInvoice(id, "kopi-nusantara");
        vm.expectRevert(PayeeGuard.InvoiceNotOpen.selector);
        guard.payInvoice(id, "kopi-nusantara");
        vm.stopPrank();
    }

    function test_wrongNameReverts() public {
        bytes32 id = _invoice(25e6);
        vm.startPrank(payer);
        token.approve(address(guard), 25e6);
        vm.expectRevert(PayeeGuard.NameMismatch.selector);
        guard.payInvoice(id, "kopi-nusantaraa"); // look-alike name shown to payer
        vm.stopPrank();
    }

    function test_expiredReverts() public {
        bytes32 id = _invoice(25e6);
        vm.warp(expiry + 1);
        vm.startPrank(payer);
        token.approve(address(guard), 25e6);
        vm.expectRevert(PayeeGuard.InvoiceExpired.selector);
        guard.payInvoice(id, "kopi-nusantara");
        vm.stopPrank();
    }

    function test_cancelByMerchantOnly() public {
        bytes32 id = _invoice(25e6);
        vm.prank(attacker);
        vm.expectRevert(PayeeGuard.NotPayeeOwner.selector);
        guard.cancelInvoice(id);
        vm.prank(merchant);
        guard.cancelInvoice(id);
        vm.startPrank(payer);
        token.approve(address(guard), 25e6);
        vm.expectRevert(PayeeGuard.InvoiceNotOpen.selector);
        guard.payInvoice(id, "kopi-nusantara");
        vm.stopPrank();
    }

    function test_twoStepNameTransfer() public {
        vm.prank(merchant);
        guard.proposePayeeTransfer("kopi-nusantara", merchant2);
        // Not yet moved: old owner still resolves, attacker cannot accept.
        (bool ok,) = guard.verifyPayee("kopi-nusantara", merchant);
        assertTrue(ok);
        vm.prank(attacker);
        vm.expectRevert(PayeeGuard.NoPendingTransfer.selector);
        guard.acceptPayeeTransfer("kopi-nusantara");
        vm.prank(merchant2);
        guard.acceptPayeeTransfer("kopi-nusantara");
        (bool ok2, address actual) = guard.verifyPayee("kopi-nusantara", merchant2);
        assertTrue(ok2);
        assertEq(actual, merchant2);
    }

    function test_payAfterNameMovedReverts() public {
        bytes32 id = _invoice(25e6);
        vm.prank(merchant);
        guard.proposePayeeTransfer("kopi-nusantara", merchant2);
        vm.prank(merchant2);
        guard.acceptPayeeTransfer("kopi-nusantara");
        vm.startPrank(payer);
        token.approve(address(guard), 25e6);
        vm.expectRevert(PayeeGuard.PayeeChanged.selector);
        guard.payInvoice(id, "kopi-nusantara");
        vm.stopPrank();
        assertEq(token.balanceOf(merchant2), 0);
    }

    function test_payWithPermitOneTx() public {
        bytes32 id = _invoice(25e6);
        address signer = vm.addr(payerKey);
        uint256 deadline = block.timestamp + 1 hours;
        bytes32 structHash = keccak256(
            abi.encode(
                keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                signer,
                address(guard),
                25e6,
                token.nonces(signer),
                deadline
            )
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(payerKey, digest);
        vm.prank(signer);
        guard.payInvoiceWithPermit(id, "kopi-nusantara", deadline, v, r, s);
        assertEq(token.balanceOf(merchant), 25e6);
    }

    function test_unknownInvoiceReverts() public {
        vm.expectRevert(PayeeGuard.InvoiceNotFound.selector);
        guard.getInvoice(bytes32(uint256(12345)));
    }

    function test_invoiceIdsUnguessableAndUnique() public {
        bytes32 a = _invoice(25e6);
        vm.prank(merchant);
        bytes32 b = guard.createInvoice("kopi-nusantara", 25e6, expiry, keccak256("INV-001"), keccak256("salt-2"));
        assertTrue(a != b);
    }
}
