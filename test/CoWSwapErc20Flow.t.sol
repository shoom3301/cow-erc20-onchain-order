// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "forge-std/Test.sol";
import "../src/CoWSwapErc20Flow.sol";
import "../src/interfaces/ICoWSwapErc20Flow.sol";
import "../src/interfaces/ICoWSwapOnchainOrders.sol";
import "../src/libraries/Erc20FlowOrder.sol";
import "../src/libraries/CoWSwapEip712.sol";
import "../src/vendored/GPv2Order.sol";
import "../src/vendored/IERC20.sol";
import "../src/vendored/GPv2EIP1271.sol";
import "./helpers/MockSettlement.sol";
import "./helpers/MockERC20.sol";
import "./helpers/MockERC20NoReturn.sol";
import "./helpers/MockERC20FoT.sol";

contract CoWSwapErc20FlowConstructionTest is Test {
    address constant VAULT_RELAYER = address(0xDEADBEEF);

    function test_constructor_setsImmutables() public {
        MockSettlement settlement = new MockSettlement(VAULT_RELAYER);
        CoWSwapErc20Flow flow = new CoWSwapErc20Flow(settlement);
        assertEq(address(flow.cowSwapSettlement()), address(settlement));
        assertEq(flow.vaultRelayer(), VAULT_RELAYER);
    }

    function test_isValidSignature_unknownOrder_returnsFailure() public {
        MockSettlement settlement = new MockSettlement(VAULT_RELAYER);
        CoWSwapErc20Flow flow = new CoWSwapErc20Flow(settlement);
        bytes4 result = flow.isValidSignature(bytes32(uint256(0xDEAD)), "");
        assertEq(result, bytes4(type(uint32).max));
    }
}
