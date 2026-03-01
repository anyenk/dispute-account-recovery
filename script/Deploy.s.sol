// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/modules/DisputeRecoveryModule.sol";

contract DeployScript is Script {
    // Kleros arbitrator addresses
    address constant KLEROS_MAINNET = 0x988b3A538b618C7A603e1c11Ab82Cd16dbE28069;
    address constant KLEROS_SEPOLIA = 0x90992fb4E15ce0C59aEFfb376460Fda4Ee19C879;

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        // Determine arbitrator based on chain
        address arbitrator;
        if (block.chainid == 1) {
            arbitrator = KLEROS_MAINNET;
        } else if (block.chainid == 11155111) {
            arbitrator = KLEROS_SEPOLIA;
        } else {
            revert("Unsupported chain");
        }

        // Extra data: General Court (0), 3 jurors
        bytes memory extraData = abi.encodePacked(uint96(0), uint96(3));

        vm.startBroadcast(deployerPrivateKey);

        DisputeRecoveryModule module = new DisputeRecoveryModule(
            arbitrator,
            extraData
        );

        console.log("DisputeRecoveryModule deployed at:", address(module));
        console.log("Arbitrator:", arbitrator);

        vm.stopBroadcast();
    }
}
