// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {PayeeGuard} from "../src/PayeeGuard.sol";
import {MockUSD8} from "../src/MockUSD8.sol";

/// @notice Deploy PayeeGuard.
///         Aevum testnet:  TUSD8=0x456569838f1d43009A91ebA4263147Afd7233483
///         Local anvil:    leave TUSD8 unset to deploy a MockUSD8 too.
/// Usage (Aevum, legacy txs required):
///   TUSD8=0x4565...3483 forge script script/Deploy.s.sol \
///     --rpc-url https://rpc-test.qday.info --legacy --broadcast \
///     --private-key $DEPLOYER_KEY
contract Deploy is Script {
    function run() external returns (PayeeGuard guard, address token) {
        token = vm.envOr("TUSD8", address(0));
        vm.startBroadcast();
        if (token == address(0)) {
            token = address(new MockUSD8());
            console.log("MockUSD8:", token);
        }
        guard = new PayeeGuard(token);
        vm.stopBroadcast();
        console.log("PayeeGuard:", address(guard));
        console.log("Token:", token);
        console.log("ChainId:", block.chainid);
    }
}
