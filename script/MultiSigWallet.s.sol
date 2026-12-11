// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {MultiSigWallet} from "../src/MultiSigWallet.sol";

/**
 * @title MultiSigWalletScript
 * @notice Deployment script for MultiSigWallet.
 *
 * Usage:
 *   Local Anvil:
 *     export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
 *     forge script script/MultiSigWallet.s.sol:MultiSigWalletScript --rpc-url http://127.0.0.1:8545 --broadcast
 *
 *   Sepolia:
 *     source .env
 *     forge script script/MultiSigWallet.s.sol:MultiSigWalletScript --rpc-url $SEPOLIA_RPC_URL --broadcast --verify
 *
 * Environment:
 *   PRIVATE_KEY       - Deployer private key
 *   OWNER1, OWNER2, OWNER3 (optional) - Override default owners
 *   REQUIRED          - Number of confirmations required (default 2)
 */
contract MultiSigWalletScript is Script {
    function setUp() public {}

    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        // Default owners (Anvil accounts 0,1,2) – override via env if needed
        address owner1 = vm.envOr("OWNER1", address(0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266));
        address owner2 = vm.envOr("OWNER2", address(0x70997970C51812dc3A010C7d01b50e0d17dc79C8));
        address owner3 = vm.envOr("OWNER3", address(0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC));
        uint256 required = vm.envOr("REQUIRED", uint256(2));

        address[] memory owners = new address[](3);
        owners[0] = owner1;
        owners[1] = owner2;
        owners[2] = owner3;

        vm.startBroadcast(deployerPrivateKey);

        MultiSigWallet wallet = new MultiSigWallet(owners, required);

        console2.log("MultiSigWallet deployed at:", address(wallet));
        console2.log("Required confirmations:", wallet.numConfirmationsRequired());
        console2.log("Owners:");
        address[] memory o = wallet.getOwners();
        for (uint256 i = 0; i < o.length; i++) {
            console2.log("  ", o[i]);
        }

        vm.stopBroadcast();
    }
}
