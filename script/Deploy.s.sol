// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "forge-std/Script.sol";
import "../src/CoWSwapErc20Flow.sol";
import "../src/interfaces/ICoWSwapSettlement.sol";

/// @title Deploy CoWSwapErc20Flow
/// @notice Deploys `CoWSwapErc20Flow` pointing at CoW Protocol's GPv2Settlement.
///         The settlement address is the same on every chain CoW Swap supports
///         (Mainnet, Sepolia, Gnosis, Arbitrum, Base, etc.) — override with
///         `COW_SETTLEMENT` env var if needed.
contract Deploy is Script {
    address constant DEFAULT_SETTLEMENT = 0x9008D19f58AAbD9eD0D60971565AA8510560ab41;

    function run() external returns (CoWSwapErc20Flow flow) {
        address settlement = vm.envOr("COW_SETTLEMENT", DEFAULT_SETTLEMENT);

        vm.startBroadcast();
        flow = new CoWSwapErc20Flow(ICoWSwapSettlement(settlement));
        vm.stopBroadcast();

        console2.log("CoWSwapErc20Flow deployed at:", address(flow));
        console2.log("Settlement:                  ", settlement);
        console2.log("Vault relayer:               ", flow.vaultRelayer());
    }
}
