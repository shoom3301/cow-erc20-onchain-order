// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "../vendored/GPv2Order.sol";
import "../vendored/IERC20.sol";

/// @title CoW Swap ERC-20 Flow Order Library
/// @author CoW Swap Developers
library Erc20FlowOrder {
    /// @dev Struct collecting all parameters of an ERC-20 flow order stored onchain.
    struct OnchainData {
        /// @dev The address of the user whom the order belongs to.
        address owner;
        /// @dev The latest timestamp in seconds when the order can be settled.
        uint32 validTo;
    }

    /// @dev Data describing all parameters of an ERC-20 flow order.
    struct Data {
        /// @dev The address of the token that should be sold for `buyToken`.
        IERC20 sellToken;
        /// @dev The address of the token that should be bought for `sellToken`.
        IERC20 buyToken;
        /// @dev The address that should receive the proceeds from the order. Must be non-zero.
        address receiver;
        /// @dev The exact amount of `sellToken` that should be sold in this order.
        uint256 sellAmount;
        /// @dev The minimum amount of `buyToken` that should be received to settle this order.
        uint256 buyAmount;
        /// @dev Extra data to include in the order. Used by the CoW Swap infrastructure as
        ///      extra information on the order; has no direct effect on onchain execution.
        bytes32 appData;
        /// @dev The last timestamp in seconds from which the order can be settled
        ///      (the order cannot resolve after this timestamp).
        uint32 validTo;
        /// @dev Flag indicating whether the order is fill-or-kill or can be filled partially.
        bool partiallyFillable;
        /// @dev The quote id obtained from the CoW Swap API to lock in the current price.
        ///      Not used onchain but emitted in `OrderPlacement` so the orderbook can match it.
        int64 quoteId;
    }

    /// @dev An order owned by this address has not yet been assigned.
    address internal constant NO_OWNER = address(0);

    /// @dev An order owned by this address has been invalidated.
    address internal constant INVALIDATED_OWNER = address(type(uint160).max);

    /// @dev Error returned if the receiver of the ERC-20 flow order is unspecified
    ///      (`GPv2Order.RECEIVER_SAME_AS_OWNER`). The order's owner is the flow contract,
    ///      so any tokens sent there would be lost.
    error ReceiverMustBeSet();

    /// @dev Transforms an ERC-20 flow order into the CoW Swap order that can be settled by the flow contract.
    ///      Note that the inner CoW order's `validTo` is `type(uint32).max` so the order never expires
    ///      from the settlement contract's perspective; the outer validity window is enforced via EIP-1271.
    function toCoWSwapOrder(Data memory order)
        internal
        pure
        returns (GPv2Order.Data memory)
    {
        if (order.receiver == GPv2Order.RECEIVER_SAME_AS_OWNER) {
            revert ReceiverMustBeSet();
        }

        return GPv2Order.Data({
            sellToken:         order.sellToken,
            buyToken:          order.buyToken,
            receiver:          order.receiver,
            sellAmount:        order.sellAmount,
            buyAmount:         order.buyAmount,
            // See note above re: type(uint32).max
            validTo:           type(uint32).max,
            appData:           order.appData,
            // Always zero — fee handling is out of scope for the flow contract.
            feeAmount:         0,
            kind:              GPv2Order.KIND_SELL,
            partiallyFillable: order.partiallyFillable,
            sellTokenBalance:  GPv2Order.BALANCE_ERC20,
            buyTokenBalance:   GPv2Order.BALANCE_ERC20
        });
    }
}
