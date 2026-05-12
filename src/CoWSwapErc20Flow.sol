// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "./libraries/Erc20FlowOrder.sol";
import "./interfaces/ICoWSwapSettlement.sol";
import "./interfaces/ICoWSwapErc20Flow.sol";
import "./mixins/CoWSwapOnchainOrders.sol";
import "./vendored/GPv2Order.sol";
import "./vendored/GPv2EIP1271.sol";
import "./vendored/IERC20.sol";
import "./vendored/SafeERC20.sol";

/// @title CoW Swap ERC-20 Flow
/// @author CoW Swap Developers
/// @notice ERC-20 analogue of CoWSwapEthFlow: lets any address create a CoW Protocol order
///         entirely onchain for an arbitrary ERC-20 sellToken. The contract custodies the
///         sellToken and signs the order via EIP-1271.
contract CoWSwapErc20Flow is
    CoWSwapOnchainOrders,
    EIP1271Verifier,
    ICoWSwapErc20Flow
{
    using Erc20FlowOrder for Erc20FlowOrder.Data;
    using GPv2Order      for GPv2Order.Data;
    using GPv2Order      for bytes;
    using SafeERC20      for IERC20;

    /// @dev The CoW Swap settlement contract used to settle orders created here.
    ICoWSwapSettlement public immutable cowSwapSettlement;

    /// @dev The vault relayer address that pulls sellToken on settlement; cached at construction.
    address public immutable vaultRelayer;

    /// @dev orderHash → onchain metadata (owner, outer validTo).
    mapping(bytes32 => Erc20FlowOrder.OnchainData) public orders;

    /// @dev Tracks whether the vault relayer has been approved for each sellToken.
    ///      Approval is lazy: the first createOrder for a token approves to type(uint256).max.
    mapping(IERC20 => bool) public approvedSellTokens;

    constructor(ICoWSwapSettlement _settlement)
        CoWSwapOnchainOrders(address(_settlement))
    {
        cowSwapSettlement = _settlement;
        vaultRelayer = _settlement.vaultRelayer();
    }

    /// @inheritdoc ICoWSwapErc20Flow
    function createOrder(Erc20FlowOrder.Data calldata order)
        external
        override
        returns (bytes32 orderHash)
    {
        if (order.sellAmount == 0) {
            revert NotAllowedZeroSellAmount();
        }
        // solhint-disable-next-line not-rely-on-time
        if (order.validTo < block.timestamp) {
            revert OrderIsAlreadyExpired();
        }

        // Pull sellToken with fee-on-transfer detection.
        uint256 balanceBefore = order.sellToken.balanceOf(address(this));
        order.sellToken.safeTransferFrom(msg.sender, address(this), order.sellAmount);
        uint256 balanceAfter = order.sellToken.balanceOf(address(this));
        if (balanceAfter - balanceBefore != order.sellAmount) {
            revert SellTokenTransferIncomplete();
        }

        // Lazy-approve vault relayer for this sellToken once.
        if (!approvedSellTokens[order.sellToken]) {
            order.sellToken.safeApprove(vaultRelayer, type(uint256).max);
            approvedSellTokens[order.sellToken] = true;
        }

        Erc20FlowOrder.OnchainData memory onchainData =
            Erc20FlowOrder.OnchainData(msg.sender, order.validTo);

        OnchainSignature memory signature = OnchainSignature(
            OnchainSigningScheme.Eip1271,
            abi.encodePacked(address(this))
        );

        // Extra info for the CoW orderbook to pick up this onchain order.
        bytes memory data = abi.encodePacked(order.quoteId, onchainData.validTo);

        orderHash = broadcastOrder(
            onchainData.owner,
            order.toCoWSwapOrder(),
            signature,
            data
        );

        if (orders[orderHash].owner != Erc20FlowOrder.NO_OWNER) {
            revert OrderIsAlreadyOwned(orderHash);
        }
        orders[orderHash] = onchainData;
    }

    /// @inheritdoc ICoWSwapErc20Flow
    function invalidateOrdersIgnoringNotAllowed(
        Erc20FlowOrder.Data[] calldata orderArray
    ) external override {
        for (uint256 i = 0; i < orderArray.length; i++) {
            _invalidateOrder(orderArray[i], false);
        }
    }

    /// @inheritdoc ICoWSwapErc20Flow
    function invalidateOrder(Erc20FlowOrder.Data calldata order) external override {
        _invalidateOrder(order, true);
    }

    /// @inheritdoc ICoWSwapErc20Flow
    function isValidSignature(bytes32 orderHash, bytes memory)
        external
        view
        override(EIP1271Verifier, ICoWSwapErc20Flow)
        returns (bytes4)
    {
        Erc20FlowOrder.OnchainData memory orderData = orders[orderHash];
        if (
            (orderData.owner != Erc20FlowOrder.NO_OWNER) &&
            (orderData.owner != Erc20FlowOrder.INVALIDATED_OWNER) &&
            // solhint-disable-next-line not-rely-on-time
            (orderData.validTo >= block.timestamp)
        ) {
            return GPv2EIP1271.MAGICVALUE;
        }
        return bytes4(type(uint32).max);
    }

    /// @dev Internal invalidation. If `revertOnInvalidDeletion` is false, silently returns
    ///      instead of reverting when the order can't be invalidated by the caller.
    function _invalidateOrder(
        Erc20FlowOrder.Data calldata order,
        bool revertOnInvalidDeletion
    ) internal {
        GPv2Order.Data memory cowOrder = order.toCoWSwapOrder();
        bytes32 orderHash = cowOrder.hash(cowSwapDomainSeparator);

        Erc20FlowOrder.OnchainData memory orderData = orders[orderHash];

        // solhint-disable-next-line not-rely-on-time
        bool isTradable = orderData.validTo >= block.timestamp;
        if (
            orderData.owner == Erc20FlowOrder.INVALIDATED_OWNER ||
            orderData.owner == Erc20FlowOrder.NO_OWNER ||
            (isTradable && orderData.owner != msg.sender)
        ) {
            if (revertOnInvalidDeletion) {
                revert NotAllowedToInvalidateOrder(orderHash);
            } else {
                return;
            }
        }

        orders[orderHash].owner = Erc20FlowOrder.INVALIDATED_OWNER;

        bytes memory orderUid = new bytes(GPv2Order.UID_LENGTH);
        orderUid.packOrderUidParams(orderHash, address(this), cowOrder.validTo);

        if (isTradable) {
            emit OrderInvalidation(orderUid);
        } else {
            emit OrderRefund(orderUid, msg.sender);
        }

        uint256 filled = cowSwapSettlement.filledAmount(orderUid);
        // Underflow-safe: filled <= sellAmount.
        uint256 refund;
        unchecked {
            refund = cowOrder.sellAmount - filled;
        }

        cowOrder.sellToken.safeTransfer(orderData.owner, refund);
    }
}
