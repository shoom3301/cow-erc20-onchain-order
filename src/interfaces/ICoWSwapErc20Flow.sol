// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "../libraries/Erc20FlowOrder.sol";

/// @title CoW Swap ERC-20 Flow Event Interface
/// @author CoW Swap Developers
interface ICoWSwapErc20FlowEvents {
    /// @dev Emitted when an order is refunded after expiry. Distinct from `OrderInvalidation` so
    ///      callers can distinguish an owner-cancelled order from a post-expiry refund.
    /// @param orderUid CoW Swap's unique identifier of the refunded order.
    /// @param refunder The address that triggered the refund.
    event OrderRefund(bytes orderUid, address indexed refunder);
}

/// @title CoW Swap ERC-20 Flow Interface
/// @author CoW Swap Developers
interface ICoWSwapErc20Flow is ICoWSwapErc20FlowEvents {
    /// @dev Thrown when creating an order whose hash is already assigned.
    error OrderIsAlreadyOwned(bytes32 orderHash);

    /// @dev Thrown when creating an order that would be expired at the time of creation.
    error OrderIsAlreadyExpired();

    /// @dev Thrown when creating an order with `sellAmount == 0`.
    error NotAllowedZeroSellAmount();

    /// @dev Thrown when invalidating an order in a state that disallows it.
    error NotAllowedToInvalidateOrder(bytes32 orderHash);

    /// @dev Thrown when the contract's balance increase from `transferFrom` is less than `sellAmount`.
    ///      Typically caused by fee-on-transfer or rebasing tokens.
    error SellTokenTransferIncomplete();

    /// @dev Creates and broadcasts an ERC-20 flow order. The caller becomes the owner of the order
    ///      and must have approved this contract for at least `sellAmount` of `sellToken`.
    /// @param order The data describing the order to be created.
    /// @return orderHash The hash of the CoW Swap order created to settle the new ERC-20 order.
    function createOrder(Erc20FlowOrder.Data calldata order)
        external
        returns (bytes32 orderHash);

    /// @dev Marks existing ERC-20 flow orders as invalid and refunds untraded sellToken for each.
    ///      Silently ignores orders that cannot be invalidated.
    function invalidateOrdersIgnoringNotAllowed(
        Erc20FlowOrder.Data[] calldata orderArray
    ) external;

    /// @dev Marks an existing ERC-20 flow order as invalid and refunds the untraded sellToken.
    function invalidateOrder(Erc20FlowOrder.Data calldata order) external;

    /// @dev EIP-1271-compliant onchain signature verification.
    /// @param orderHash CoW Swap EIP-712 signing hash for the order.
    /// @return magicValue The EIP-1271 magic value on success, or `0xffffffff` otherwise.
    function isValidSignature(bytes32 orderHash, bytes memory)
        external
        view
        returns (bytes4 magicValue);
}
