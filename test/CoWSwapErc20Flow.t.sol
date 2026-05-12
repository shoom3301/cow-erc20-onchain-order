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

// ----------------------------------------------------------------------
// Shared base for createOrder / invalidateOrder tests
// ----------------------------------------------------------------------

abstract contract CoWSwapErc20FlowTestBase is Test, ICoWSwapOnchainOrders, ICoWSwapErc20FlowEvents {
    address constant VAULT_RELAYER = address(0xDEADBEEF);
    address constant USER          = address(0xAAAA);
    address constant RECEIVER      = address(0xBBBB);

    MockSettlement   settlement;
    CoWSwapErc20Flow flow;
    MockERC20        sellToken;
    MockERC20        buyToken;

    function setUp() public virtual {
        settlement = new MockSettlement(VAULT_RELAYER);
        flow       = new CoWSwapErc20Flow(settlement);
        sellToken  = new MockERC20();
        buyToken   = new MockERC20();
    }

    function _baseOrder() internal view returns (Erc20FlowOrder.Data memory) {
        return Erc20FlowOrder.Data({
            sellToken: IERC20(address(sellToken)),
            buyToken:  IERC20(address(buyToken)),
            receiver:  RECEIVER,
            sellAmount: 1 ether,
            buyAmount:  2_000_000,
            appData:    bytes32(uint256(0x42)),
            validTo:    uint32(block.timestamp + 30 minutes),
            partiallyFillable: false,
            quoteId:    int64(123)
        });
    }

    function _fundAndApprove(address user, uint256 amount) internal {
        sellToken.mint(user, amount);
        vm.prank(user);
        sellToken.approve(address(flow), amount);
    }
}

contract CoWSwapErc20FlowCreateOrderTest is CoWSwapErc20FlowTestBase {
    function test_createOrder_pullsSellAmountFromCaller() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount);

        vm.prank(USER);
        flow.createOrder(order);

        assertEq(sellToken.balanceOf(USER), 0);
        assertEq(sellToken.balanceOf(address(flow)), order.sellAmount);
    }

    function test_createOrder_storesOwnerAndValidTo() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount);

        vm.prank(USER);
        bytes32 hash = flow.createOrder(order);

        (address owner_, uint32 validTo_) = flow.orders(hash);
        assertEq(owner_, USER);
        assertEq(uint256(validTo_), uint256(order.validTo));
    }

    function test_createOrder_returnsCorrectOrderHash() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount);

        GPv2Order.Data memory cow = Erc20FlowOrder.toCoWSwapOrder(order);
        bytes32 expected = GPv2Order.hash(cow, CoWSwapEip712.domainSeparator(address(settlement)));

        vm.prank(USER);
        bytes32 actual = flow.createOrder(order);

        assertEq(actual, expected);
    }

    function test_createOrder_approvesVaultRelayerOnce() public {
        Erc20FlowOrder.Data memory order1 = _baseOrder();
        Erc20FlowOrder.Data memory order2 = _baseOrder();
        order2.appData = bytes32(uint256(0x43)); // differentiate hash

        _fundAndApprove(USER, order1.sellAmount + order2.sellAmount);

        // Approval is zero before the first order.
        assertEq(sellToken.allowance(address(flow), VAULT_RELAYER), 0);

        vm.prank(USER);
        flow.createOrder(order1);
        assertEq(sellToken.allowance(address(flow), VAULT_RELAYER), type(uint256).max);
        assertTrue(flow.approvedSellTokens(IERC20(address(sellToken))));

        // Drain allowance to prove the second order does NOT re-approve.
        vm.prank(address(flow));
        sellToken.approve(VAULT_RELAYER, 0);

        vm.prank(USER);
        flow.createOrder(order2);
        assertEq(sellToken.allowance(address(flow), VAULT_RELAYER), 0,
            "second order for the same token must skip approve");
    }

    function test_createOrder_isValidSignature_returnsMagic() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount);

        vm.prank(USER);
        bytes32 hash = flow.createOrder(order);

        assertEq(flow.isValidSignature(hash, ""), GPv2EIP1271.MAGICVALUE);
    }
}

contract CoWSwapErc20FlowCreateOrderValidationsTest is CoWSwapErc20FlowTestBase {
    function test_zeroSellAmount_reverts() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        order.sellAmount = 0;

        vm.prank(USER);
        vm.expectRevert(ICoWSwapErc20Flow.NotAllowedZeroSellAmount.selector);
        flow.createOrder(order);
    }

    function test_pastValidTo_reverts() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        vm.warp(uint256(order.validTo) + 1);

        vm.prank(USER);
        vm.expectRevert(ICoWSwapErc20Flow.OrderIsAlreadyExpired.selector);
        flow.createOrder(order);
    }

    function test_receiverZero_reverts() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        order.receiver = address(0);
        _fundAndApprove(USER, order.sellAmount);

        vm.prank(USER);
        vm.expectRevert(Erc20FlowOrder.ReceiverMustBeSet.selector);
        flow.createOrder(order);
    }

    function test_duplicateOrderHash_reverts() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount * 2);

        vm.prank(USER);
        bytes32 hash = flow.createOrder(order);

        vm.prank(USER);
        vm.expectRevert(abi.encodeWithSelector(ICoWSwapErc20Flow.OrderIsAlreadyOwned.selector, hash));
        flow.createOrder(order);
    }
}

contract CoWSwapErc20FlowTokenQuirksTest is CoWSwapErc20FlowTestBase {
    function test_usdtStyleToken_succeeds() public {
        MockERC20NoReturn weird = new MockERC20NoReturn();
        weird.mint(USER, 1 ether);
        vm.prank(USER);
        weird.approve(address(flow), 1 ether);

        Erc20FlowOrder.Data memory order = _baseOrder();
        order.sellToken = IERC20(address(weird));

        vm.prank(USER);
        flow.createOrder(order);

        assertEq(weird.balanceOf(address(flow)), 1 ether);
        assertEq(weird.allowance(address(flow), VAULT_RELAYER), type(uint256).max);
    }

    function test_feeOnTransferToken_reverts() public {
        MockERC20FoT fot = new MockERC20FoT();
        fot.mint(USER, 1 ether);
        vm.prank(USER);
        fot.approve(address(flow), 1 ether);

        Erc20FlowOrder.Data memory order = _baseOrder();
        order.sellToken = IERC20(address(fot));

        vm.prank(USER);
        vm.expectRevert(ICoWSwapErc20Flow.SellTokenTransferIncomplete.selector);
        flow.createOrder(order);
    }
}

contract CoWSwapErc20FlowIsValidSignatureTest is CoWSwapErc20FlowTestBase {
    function test_unknownOrder_returnsFailure() public {
        assertEq(flow.isValidSignature(bytes32(uint256(0xDEAD)), ""), bytes4(type(uint32).max));
    }

    function test_expiredOrder_returnsFailure() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount);
        vm.prank(USER);
        bytes32 hash = flow.createOrder(order);

        vm.warp(uint256(order.validTo) + 1);
        assertEq(flow.isValidSignature(hash, ""), bytes4(type(uint32).max));
    }

    // Invalidated-state coverage lives in the invalidateOrder tests (next task) because
    // they're the only path that writes INVALIDATED_OWNER.
}

contract CoWSwapErc20FlowInvalidateOrderTest is CoWSwapErc20FlowTestBase {
    function _createOrder() internal returns (Erc20FlowOrder.Data memory order, bytes32 hash) {
        order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount);
        vm.prank(USER);
        hash = flow.createOrder(order);
    }

    function test_ownerCancel_emitsInvalidationAndRefunds() public {
        (Erc20FlowOrder.Data memory order, bytes32 hash) = _createOrder();

        // Expected orderUid for event assertion.
        bytes memory orderUid = new bytes(GPv2Order.UID_LENGTH);
        GPv2Order.packOrderUidParams(orderUid, hash, address(flow), type(uint32).max);

        vm.expectEmit(false, false, false, true, address(flow));
        emit OrderInvalidation(orderUid);

        vm.prank(USER);
        flow.invalidateOrder(order);

        assertEq(sellToken.balanceOf(USER), order.sellAmount, "full refund expected");
        assertEq(sellToken.balanceOf(address(flow)), 0);

        (address owner_, ) = flow.orders(hash);
        assertEq(owner_, Erc20FlowOrder.INVALIDATED_OWNER);

        // After invalidation, isValidSignature must return failure even though validTo is in the future.
        assertEq(flow.isValidSignature(hash, ""), bytes4(type(uint32).max));
    }
}

contract CoWSwapErc20FlowInvalidateOrderExtraTest is CoWSwapErc20FlowTestBase {
    address constant SAMARITAN = address(0xC0DE);

    function _createOrder() internal returns (Erc20FlowOrder.Data memory order, bytes32 hash) {
        order = _baseOrder();
        _fundAndApprove(USER, order.sellAmount);
        vm.prank(USER);
        hash = flow.createOrder(order);
    }

    function test_expiredOrder_anyoneCanRefund_emitsRefund() public {
        (Erc20FlowOrder.Data memory order, bytes32 hash) = _createOrder();
        vm.warp(uint256(order.validTo) + 1);

        bytes memory orderUid = new bytes(GPv2Order.UID_LENGTH);
        GPv2Order.packOrderUidParams(orderUid, hash, address(flow), type(uint32).max);

        vm.expectEmit(true, false, false, true, address(flow));
        emit OrderRefund(orderUid, SAMARITAN);

        vm.prank(SAMARITAN);
        flow.invalidateOrder(order);

        // Refund goes to the original owner (USER), not to SAMARITAN.
        assertEq(sellToken.balanceOf(USER), order.sellAmount);
        assertEq(sellToken.balanceOf(SAMARITAN), 0);
    }

    function test_partialFill_refundIsRemainder() public {
        (Erc20FlowOrder.Data memory order, bytes32 hash) = _createOrder();

        bytes memory orderUid = new bytes(GPv2Order.UID_LENGTH);
        GPv2Order.packOrderUidParams(orderUid, hash, address(flow), type(uint32).max);

        // Simulate a partial fill of 30% by the settlement contract.
        uint256 filled = (order.sellAmount * 3) / 10;
        settlement.setFilled(orderUid, filled);
        // Simulate the settlement having pulled `filled` sellToken from the flow contract.
        vm.prank(address(flow));
        sellToken.transfer(address(0xFEED), filled);

        vm.prank(USER);
        flow.invalidateOrder(order);

        assertEq(sellToken.balanceOf(USER), order.sellAmount - filled);
    }

    function test_nonOwner_whileTradable_reverts() public {
        (Erc20FlowOrder.Data memory order, bytes32 hash) = _createOrder();
        vm.prank(SAMARITAN);
        vm.expectRevert(abi.encodeWithSelector(ICoWSwapErc20Flow.NotAllowedToInvalidateOrder.selector, hash));
        flow.invalidateOrder(order);
    }

    function test_doubleInvalidate_reverts() public {
        (Erc20FlowOrder.Data memory order, bytes32 hash) = _createOrder();
        vm.prank(USER);
        flow.invalidateOrder(order);

        vm.prank(USER);
        vm.expectRevert(abi.encodeWithSelector(ICoWSwapErc20Flow.NotAllowedToInvalidateOrder.selector, hash));
        flow.invalidateOrder(order);
    }

    function test_unknownOrder_reverts() public {
        Erc20FlowOrder.Data memory order = _baseOrder();
        // Not created — orders[hash].owner == NO_OWNER.
        GPv2Order.Data memory cow = Erc20FlowOrder.toCoWSwapOrder(order);
        bytes32 hash = GPv2Order.hash(cow, CoWSwapEip712.domainSeparator(address(settlement)));

        vm.prank(USER);
        vm.expectRevert(abi.encodeWithSelector(ICoWSwapErc20Flow.NotAllowedToInvalidateOrder.selector, hash));
        flow.invalidateOrder(order);
    }

    function test_ignoringNotAllowed_skipsBadEntries() public {
        // One valid order owned by USER, one bogus order whose hash isn't tracked.
        (Erc20FlowOrder.Data memory good, ) = _createOrder();
        Erc20FlowOrder.Data memory bogus = _baseOrder();
        bogus.appData = bytes32(uint256(0xFFFF));

        Erc20FlowOrder.Data[] memory batch = new Erc20FlowOrder.Data[](2);
        batch[0] = good;
        batch[1] = bogus;

        vm.prank(USER);
        flow.invalidateOrdersIgnoringNotAllowed(batch); // must not revert

        assertEq(sellToken.balanceOf(USER), good.sellAmount);
    }
}
