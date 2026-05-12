# `CoWSwapErc20Flow` — Onchain ERC-20 → ERC-20 order creation for CoW Protocol

**Status:** Approved 2026-05-12
**Repo:** `cow-erc20-onchain-order` (new, standalone)
**Author:** alexandr@cow.fi

## 1. Goal

Provide a smart contract that lets any address create CoW Protocol orders entirely onchain, for any ERC-20 → ERC-20 swap, with the contract acting as the order's owner and signer via EIP-1271.

This mirrors the role `CoWSwapEthFlow` plays for native ETH → ERC-20 swaps, but for arbitrary ERC-20 sell tokens. The contract custodies the sell token while the order is open, signs the order via EIP-1271, and refunds the unfilled remainder on invalidation or expiry.

## 2. Non-goals

- Native ETH as sellToken. Users wanting WETH-as-sellToken wrap themselves; users wanting native ETH continue using `CoWSwapEthFlow`.
- Fee-on-transfer / rebasing token support. Such tokens are rejected via a post-transfer balance check.
- Allowlists, admin keys, governance, upgrade proxies. The contract is permissionless and immutable.
- Buy orders. Same as EthFlow, only `KIND_SELL` is supported.
- A pre-deposit / pool model. Each order pulls its sellAmount on creation.

## 3. Design summary

A single permissionless contract: `CoWSwapErc20Flow`. Users approve it for `sellAmount` of the sellToken, then call `createOrder(...)`. The contract pulls the tokens, lazily approves the CoW Swap vault relayer the first time it sees a given sellToken, emits the standard `OrderPlacement` event, and records ownership of the order hash. EIP-1271 `isValidSignature` returns the magic value while the order is owned and still within its outer `validTo`. Owners (or anyone, once expired) call `invalidateOrder` to clear the order and reclaim the unfilled sellToken balance.

Custody model, robustness to non-standard ERC-20 returns, per-order partial-fill flag, refund-on-invalidate semantics, and naming were chosen during brainstorming (2026-05-12).

## 4. Repo layout

Standalone Foundry project at `/Users/shoom/IdeaProjects/cow-erc20-onchain-order`, conventions mirror `ethflowcontract`:

```
cow-erc20-onchain-order/
├── foundry.toml
├── package.json                      # prettier + solhint scripts (parity)
├── remappings.txt                    # if needed
├── .gitignore
├── readme.md
├── lib/forge-std/                    # git submodule
├── src/
│   ├── CoWSwapErc20Flow.sol
│   ├── interfaces/
│   │   ├── ICoWSwapErc20Flow.sol
│   │   ├── ICoWSwapOnchainOrders.sol
│   │   └── ICoWSwapSettlement.sol
│   ├── libraries/
│   │   ├── Erc20FlowOrder.sol
│   │   └── CoWSwapEip712.sol
│   ├── mixins/
│   │   └── CoWSwapOnchainOrders.sol
│   └── vendored/
│       ├── GPv2Order.sol
│       ├── GPv2EIP1271.sol
│       ├── IERC20.sol
│       └── SafeERC20.sol             # new
└── test/
    ├── CoWSwapErc20Flow.t.sol
    ├── Erc20FlowOrder.t.sol
    └── CoWSwapOnchainOrders.t.sol    # optional, ported
```

Files in `interfaces/`, `libraries/`, `mixins/`, and `vendored/` other than `SafeERC20.sol` and the new `Erc20FlowOrder.sol` / `ICoWSwapErc20Flow.sol` are copied verbatim from `ethflowcontract` with LGPL-3.0-or-later headers preserved. Specifically: `GPv2Order.sol`, `GPv2EIP1271.sol`, `IERC20.sol`, `CoWSwapEip712.sol`, `CoWSwapOnchainOrders.sol`, `ICoWSwapOnchainOrders.sol`, `ICoWSwapSettlement.sol` — these are general-purpose CoW Swap building blocks with no ETH-specific behavior.

## 5. `Erc20FlowOrder` library

```solidity
library Erc20FlowOrder {
    struct OnchainData {
        address owner;          // order owner; receives refund; can invalidate while valid
        uint32  validTo;        // outer validity window enforced via EIP-1271
    }

    struct Data {
        IERC20  sellToken;
        IERC20  buyToken;
        address receiver;       // must be non-zero
        uint256 sellAmount;
        uint256 buyAmount;
        bytes32 appData;
        uint32  validTo;
        bool    partiallyFillable;
        int64   quoteId;        // emitted in OrderPlacement data
    }

    address internal constant NO_OWNER          = address(0);
    address internal constant INVALIDATED_OWNER = address(type(uint160).max);

    error ReceiverMustBeSet();

    function toCoWSwapOrder(Data memory order)
        internal pure returns (GPv2Order.Data memory);
}
```

`toCoWSwapOrder` mirrors `EthFlowOrder.toCoWSwapOrder`, with two material differences:

- `sellToken` comes from the order struct, not from a hardcoded `wrappedNativeToken`.
- `feeAmount` on the produced `GPv2Order.Data` is `0`.

Other CoW order fields (unchanged from EthFlow):

| Field | Value |
|---|---|
| `validTo` | `type(uint32).max` (so the order never expires in settlement; outer `validTo` controls the EIP-1271 window — this prevents `freeFilledAmountStorage` from being callable) |
| `kind` | `GPv2Order.KIND_SELL` |
| `sellTokenBalance` | `GPv2Order.BALANCE_ERC20` |
| `buyTokenBalance` | `GPv2Order.BALANCE_ERC20` |

`receiver == RECEIVER_SAME_AS_OWNER (address(0))` is rejected by `toCoWSwapOrder` (same as EthFlow): the order's owner is the flow contract itself, and any ERC-20 sent here would be lost.

## 6. `SafeERC20` vendored helper

`src/vendored/SafeERC20.sol`, ~40 lines, no external deps. Provides exactly the three calls the contract uses:

- `safeTransfer(IERC20, address to, uint256 value)`
- `safeTransferFrom(IERC20, address from, address to, uint256 value)`
- `safeApprove(IERC20, address spender, uint256 value)`

Behavior:

- USDT-compatible: tolerates non-standard `transfer`/`approve` that return no data — treat empty return as success.
- Requires `address(token).code.length > 0` to prevent silent success against EOAs / wrong addresses.
- No `forceApprove` needed: we approve `type(uint256).max` exactly once per sellToken (lazy), so the USDT "approve-from-non-zero" pitfall never triggers.
- Reverts with `SafeERC20FailedOperation(address token)`.

## 7. `CoWSwapErc20Flow` contract

### Inheritance & state

```solidity
contract CoWSwapErc20Flow is CoWSwapOnchainOrders, EIP1271Verifier, ICoWSwapErc20Flow {
    using Erc20FlowOrder for Erc20FlowOrder.Data;
    using GPv2Order      for GPv2Order.Data;
    using GPv2Order      for bytes;
    using SafeERC20      for IERC20;

    ICoWSwapSettlement public immutable cowSwapSettlement;
    address            public immutable vaultRelayer;

    mapping(bytes32 => Erc20FlowOrder.OnchainData) public orders;
    mapping(IERC20 => bool)                        public approvedSellTokens;

    constructor(ICoWSwapSettlement _settlement)
        CoWSwapOnchainOrders(address(_settlement))
    {
        cowSwapSettlement = _settlement;
        vaultRelayer      = _settlement.vaultRelayer();
    }
}
```

Differences from `CoWSwapEthFlow`:

- No `IWrappedNativeToken` immutable; no `receive()`; no constructor approval.
- `approvedSellTokens` tracks per-token approvals so each token is approved to the vault relayer exactly once.

### `createOrder(Erc20FlowOrder.Data calldata order) external returns (bytes32 orderHash)`

Non-payable.

1. Validate:
   - `order.sellAmount > 0` else revert `NotAllowedZeroSellAmount()`.
   - `order.validTo >= block.timestamp` else revert `OrderIsAlreadyExpired()`.
   - Receiver check happens inside `toCoWSwapOrder` (`ReceiverMustBeSet()` if zero).
2. Pull sellToken with FoT detection:
   - `before = sellToken.balanceOf(address(this))`.
   - `sellToken.safeTransferFrom(msg.sender, address(this), order.sellAmount)`.
   - Require `sellToken.balanceOf(address(this)) - before == order.sellAmount` else revert `SellTokenTransferIncomplete()`.
3. Lazy approve vault relayer:
   - If `!approvedSellTokens[order.sellToken]`: `order.sellToken.safeApprove(vaultRelayer, type(uint256).max);` and set the flag.
4. Build & broadcast:
   - `onchainData = OnchainData(msg.sender, order.validTo)`.
   - `signature  = OnchainSignature(Eip1271, abi.encodePacked(address(this)))`.
   - `data       = abi.encodePacked(order.quoteId, onchainData.validTo)`.
   - `orderHash  = broadcastOrder(msg.sender, order.toCoWSwapOrder(), signature, data);`.
5. Register ownership:
   - If `orders[orderHash].owner != NO_OWNER` revert `OrderIsAlreadyOwned(orderHash)`.
   - `orders[orderHash] = onchainData`.

### `invalidateOrder(Erc20FlowOrder.Data calldata)` and `invalidateOrdersIgnoringNotAllowed(Erc20FlowOrder.Data[])`

Same shape as EthFlow's `_invalidateOrder` with the refund leg adapted to ERC-20:

1. Compute `cowOrder = order.toCoWSwapOrder()`; `orderHash = cowOrder.hash(cowSwapDomainSeparator)`.
2. Read `orderData = orders[orderHash]`; `isTradable = orderData.validTo >= block.timestamp`.
3. Reject if `INVALIDATED_OWNER` or `NO_OWNER` or (`isTradable && owner != msg.sender`) — `NotAllowedToInvalidateOrder(orderHash)` (or silently return in the `ignoringNotAllowed` variant).
4. `orders[orderHash].owner = INVALIDATED_OWNER`.
5. Build `orderUid` via `packOrderUidParams(orderHash, address(this), cowOrder.validTo)`; emit `OrderInvalidation(orderUid)` if tradable, else `OrderRefund(orderUid, msg.sender)`.
6. `filled = cowSwapSettlement.filledAmount(orderUid)`; `refund = cowOrder.sellAmount - filled` (no fee leg since `feeAmount == 0`).
7. `cowOrder.sellToken.safeTransfer(orderData.owner, refund);`.

Properties:

- Anyone can refund an expired order; the refunder is recorded in `OrderRefund.refunder`.
- The owner of a still-tradable order can cancel it themselves; this emits `OrderInvalidation`.
- Idempotent: a second call against the same order hits the `INVALIDATED_OWNER` branch and either reverts or no-ops.

### `isValidSignature(bytes32 orderHash, bytes) external view returns (bytes4)`

Identical logic to EthFlow:

```solidity
EthFlowOrder.OnchainData memory orderData = orders[orderHash];
if (orderData.owner != NO_OWNER &&
    orderData.owner != INVALIDATED_OWNER &&
    orderData.validTo >= block.timestamp) {
    return GPv2EIP1271.MAGICVALUE;
}
return bytes4(type(uint32).max);
```

The signature bytes parameter is unused; all verification data lives onchain.

## 8. `ICoWSwapErc20Flow` — public interface

Events:
- `OrderRefund(bytes orderUid, address indexed refunder)` (reused from `ICoWSwapEthFlowEvents`).
- `OrderPlacement` and `OrderInvalidation` come from `ICoWSwapOnchainOrders`.

Errors:
- `OrderIsAlreadyOwned(bytes32 orderHash)`
- `OrderIsAlreadyExpired()`
- `NotAllowedZeroSellAmount()`
- `NotAllowedToInvalidateOrder(bytes32 orderHash)`
- `SellTokenTransferIncomplete()` *(new — replaces `IncorrectEthAmount`)*
- `ReceiverMustBeSet()` (from `Erc20FlowOrder`)
- `SafeERC20FailedOperation(address token)` (from `SafeERC20`)

Dropped vs EthFlow: `IncorrectEthAmount`, `EthTransferFailed`.

Public functions:
- `createOrder(Erc20FlowOrder.Data calldata) external returns (bytes32)`
- `invalidateOrder(Erc20FlowOrder.Data calldata) external`
- `invalidateOrdersIgnoringNotAllowed(Erc20FlowOrder.Data[] calldata) external`
- `isValidSignature(bytes32, bytes) external view returns (bytes4)`

No `wrap` / `unwrap` / `wrapAll` / `receive()`.

## 9. Test plan (high-level)

`test/Erc20FlowOrder.t.sol`:
- `toCoWSwapOrder` maps every field correctly.
- Revert on `RECEIVER_SAME_AS_OWNER`.
- Inner `validTo == type(uint32).max`, `kind == KIND_SELL`, `feeAmount == 0`, balances `BALANCE_ERC20`.

`test/CoWSwapErc20Flow.t.sol`:
- `createOrder` happy path: pulls sellAmount, emits `OrderPlacement`, records `OnchainData`, returns expected hash.
- Lazy approval: first order for a token approves vault relayer to max; second order for same token does not re-approve; new token re-approves.
- FoT detection: token that transfers less than requested reverts `SellTokenTransferIncomplete`.
- USDT-style (no return data) `transferFrom`/`approve` works.
- Zero sellAmount reverts `NotAllowedZeroSellAmount`.
- Past `validTo` reverts `OrderIsAlreadyExpired`.
- Duplicate order hash reverts `OrderIsAlreadyOwned`.
- Receiver = address(0) reverts `ReceiverMustBeSet`.
- `isValidSignature`: returns MAGICVALUE only for owned, non-invalidated, non-expired orders.
- `invalidateOrder`: only owner while tradable; emits `OrderInvalidation`; transfers full `sellAmount` back; idempotent.
- `invalidateOrder` after expiry: anyone can call; emits `OrderRefund(refunder)`.
- `invalidateOrder` with partial fill: refunds `sellAmount - filledAmount`.
- `invalidateOrdersIgnoringNotAllowed`: skips invalid entries without reverting.

Use a Foundry mock ERC-20 plus a `MockSettlement` exposing `vaultRelayer()` and `filledAmount(bytes)` for the unit tests. An optional `e2e/` directory can come later if/when we want a real Sepolia fork integration test.

## 10. Open / explicit decisions

- **fee = 0 in the inner CoW order.** Chosen during brainstorming. This makes the contract independent of CoW's protocol-fee mechanics and means we don't pull a fee leg from the user. Quotes returned by the CoW API today usually have `feeAmount > 0`; callers should rebuild the order with `feeAmount = 0` and let the CoW backend price the order from the quote. *Implementation note: the contract treats this as a hard invariant — `feeAmount` is hardcoded `0` in `toCoWSwapOrder` and is not a field in `Erc20FlowOrder.Data`.*
- **Lazy approval is a one-way switch.** Once `approvedSellTokens[token] == true`, the contract never decreases the allowance. Worst case the vault relayer becomes malicious and drains every token that has ever been used; this is the same trust assumption EthFlow places on the vault relayer for WETH, scaled to N tokens. Acceptable because the vault relayer is the canonical settlement-contract dependency.
- **No native ETH support.** Explicit non-goal. Users that want a WETH sell wrap themselves.
- **FoT tokens unsupported.** Detected and rejected; not accommodated.

## 11. Out of scope for this spec

- Deployment scripts and network-specific addresses (separate follow-up).
- Cannon packaging (parity with `ethflowcontract` can be added later if desired).
- A viem/TS client for placing orders against the deployed contract — that's the *next* deliverable (the original ask).
