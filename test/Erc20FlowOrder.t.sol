// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "forge-std/Test.sol";
import "../src/libraries/Erc20FlowOrder.sol";
import "../src/vendored/GPv2Order.sol";
import "../src/vendored/IERC20.sol";

contract Erc20FlowOrderTest is Test {
    IERC20 constant SELL = IERC20(address(0x1111111111111111111111111111111111111111));
    IERC20 constant BUY  = IERC20(address(0x2222222222222222222222222222222222222222));

    function _baseOrder() internal pure returns (Erc20FlowOrder.Data memory) {
        return Erc20FlowOrder.Data({
            sellToken: SELL,
            buyToken: BUY,
            receiver: address(0xABCD),
            sellAmount: 1 ether,
            buyAmount: 2_000_000,
            appData: bytes32(uint256(0x42)),
            validTo: 1_700_000_000,
            partiallyFillable: false,
            quoteId: int64(123)
        });
    }

    function test_toCoWSwapOrder_mapsFieldsCorrectly() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        GPv2Order.Data memory cow = Erc20FlowOrder.toCoWSwapOrder(order);

        assertEq(address(cow.sellToken), address(SELL));
        assertEq(address(cow.buyToken),  address(BUY));
        assertEq(cow.receiver,           order.receiver);
        assertEq(cow.sellAmount,         order.sellAmount);
        assertEq(cow.buyAmount,          order.buyAmount);
        assertEq(cow.appData,            order.appData);
        assertEq(uint256(cow.validTo),   uint256(type(uint32).max), "inner validTo must be uint32 max");
        assertEq(cow.feeAmount,          0,                          "feeAmount must be hardcoded zero");
        assertEq(cow.kind,               GPv2Order.KIND_SELL);
        assertEq(cow.partiallyFillable,  order.partiallyFillable);
        assertEq(cow.sellTokenBalance,   GPv2Order.BALANCE_ERC20);
        assertEq(cow.buyTokenBalance,    GPv2Order.BALANCE_ERC20);
    }

    function test_toCoWSwapOrder_partiallyFillableTrue() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        order.partiallyFillable = true;
        GPv2Order.Data memory cow = Erc20FlowOrder.toCoWSwapOrder(order);
        assertTrue(cow.partiallyFillable);
    }

    function test_toCoWSwapOrder_receiverZero_reverts() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        order.receiver = address(0);
        vm.expectRevert(Erc20FlowOrder.ReceiverMustBeSet.selector);
        this.externalToCoWSwapOrder(order);
    }

    function test_constants() public {
        assertEq(Erc20FlowOrder.NO_OWNER, address(0));
        assertEq(Erc20FlowOrder.INVALIDATED_OWNER, address(type(uint160).max));
    }

    /// @dev External wrapper so `vm.expectRevert` sees the library revert at a
    ///      lower call depth than the cheatcode.
    function externalToCoWSwapOrder(Erc20FlowOrder.Data memory order)
        external
        pure
        returns (GPv2Order.Data memory)
    {
        return Erc20FlowOrder.toCoWSwapOrder(order);
    }
}
