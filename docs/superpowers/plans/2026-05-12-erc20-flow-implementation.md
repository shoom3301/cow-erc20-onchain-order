# CoWSwapErc20Flow Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the `CoWSwapErc20Flow` smart contract — an ERC-20 analogue of `CoWSwapEthFlow` — that lets any address create CoW Protocol orders for arbitrary ERC-20 → ERC-20 swaps via onchain transactions, signed by the contract through EIP-1271.

**Architecture:** Standalone Foundry project at `/Users/shoom/IdeaProjects/cow-erc20-onchain-order`. The contract custodies the sellToken while an order is open, signs via EIP-1271, and refunds on invalidation. Shared CoW Swap building blocks (`GPv2Order`, `GPv2EIP1271`, `IERC20`, `CoWSwapEip712`, `CoWSwapOnchainOrders`, `ICoWSwapOnchainOrders`, `ICoWSwapSettlement`) are vendored verbatim from the `ethflowcontract` repo. A small vendored `SafeERC20` handles USDT-style return-value quirks.

**Tech Stack:** Solidity `^0.8` (compiler 0.8.16), Foundry (`forge`), `forge-std/Test`, no other deps.

**Reference spec:** `docs/superpowers/specs/2026-05-12-erc20-flow-design.md`. The spec is the source of truth for requirements; this plan turns it into tasks.

**Working directory for all commands below:** `/Users/shoom/IdeaProjects/cow-erc20-onchain-order` unless otherwise stated.

---

## File map

Created in this plan:

| Path | Purpose |
|---|---|
| `foundry.toml` | Foundry config (mirror ethflowcontract) |
| `.gitignore` | Cache/out/env exclusions |
| `package.json` | prettier + solhint scripts |
| `readme.md` | One-paragraph overview |
| `lib/forge-std/` | Submodule |
| `src/vendored/GPv2Order.sol` | Copied from ethflowcontract |
| `src/vendored/GPv2EIP1271.sol` | Copied from ethflowcontract |
| `src/vendored/IERC20.sol` | Copied from ethflowcontract |
| `src/vendored/SafeERC20.sol` | **New** — minimal safe-call helper |
| `src/libraries/CoWSwapEip712.sol` | Copied from ethflowcontract |
| `src/libraries/Erc20FlowOrder.sol` | **New** — order struct + `toCoWSwapOrder` |
| `src/interfaces/ICoWSwapOnchainOrders.sol` | Copied from ethflowcontract |
| `src/interfaces/ICoWSwapSettlement.sol` | Copied from ethflowcontract |
| `src/interfaces/ICoWSwapErc20Flow.sol` | **New** — public interface |
| `src/mixins/CoWSwapOnchainOrders.sol` | Copied from ethflowcontract |
| `src/CoWSwapErc20Flow.sol` | **New** — main contract |
| `test/helpers/MockERC20.sol` | Test helper — standard ERC-20 |
| `test/helpers/MockERC20NoReturn.sol` | Test helper — USDT-style (no return data) |
| `test/helpers/MockERC20FoT.sol` | Test helper — fee-on-transfer |
| `test/helpers/MockSettlement.sol` | Test helper — exposes `vaultRelayer()`/`filledAmount` |
| `test/SafeERC20.t.sol` | Tests for SafeERC20 |
| `test/Erc20FlowOrder.t.sol` | Tests for Erc20FlowOrder |
| `test/CoWSwapErc20Flow.t.sol` | Tests for the main contract |

---

## Task 1: Bootstrap Foundry project

**Files:**
- Create: `foundry.toml`, `.gitignore`, `package.json`, `readme.md`, `.gitmodules` (via `forge install`)

- [ ] **Step 1: Create `.gitignore`**

Path: `/Users/shoom/IdeaProjects/cow-erc20-onchain-order/.gitignore`

```
cache/
out/
artifacts/
node_modules/
.env
```

- [ ] **Step 2: Create `foundry.toml`**

Path: `/Users/shoom/IdeaProjects/cow-erc20-onchain-order/foundry.toml`

```toml
[profile.default]
src = 'src'
out = 'out'
libs = ['lib']
solc = "0.8.16"
optimizer = true
optimizer_runs = 1000000
```

- [ ] **Step 3: Create `readme.md`**

Path: `/Users/shoom/IdeaProjects/cow-erc20-onchain-order/readme.md`

```markdown
# CoW Swap ERC-20 Flow

Smart contract that lets any address create CoW Protocol orders for ERC-20 → ERC-20 swaps entirely onchain. The ERC-20 analogue of [`CoWSwapEthFlow`](https://github.com/cowprotocol/ethflowcontract); the contract owns and signs the order via EIP-1271.

See `docs/superpowers/specs/2026-05-12-erc20-flow-design.md` for the full design.

## Build & test

```sh
forge build
forge test -vv
```
```

- [ ] **Step 4: Create `package.json`**

Path: `/Users/shoom/IdeaProjects/cow-erc20-onchain-order/package.json`

```json
{
  "license": "LGPL-3.0-or-later",
  "version": "0.1.0",
  "devDependencies": {
    "prettier": "^2.7.1",
    "prettier-plugin-solidity": "^1.0.0-beta.24",
    "solhint": "^3.3.7",
    "solhint-plugin-prettier": "^0.0.5"
  },
  "scripts": {
    "fmt": "prettier 'src/**/*.sol' -w && prettier 'test/**/*.sol' -w",
    "lint": "solhint 'src/**/*.sol' 'test/**/*.sol'"
  }
}
```

- [ ] **Step 5: Install forge-std submodule**

Run:
```sh
cd /Users/shoom/IdeaProjects/cow-erc20-onchain-order && forge install foundry-rs/forge-std --no-commit
```

Expected: creates `lib/forge-std/` and adds it to `.gitmodules`.

- [ ] **Step 6: Verify the empty project builds**

Run:
```sh
cd /Users/shoom/IdeaProjects/cow-erc20-onchain-order && forge build
```

Expected: `Compiler run successful!` (with no contracts compiled — the src dir is empty).

- [ ] **Step 7: Commit**

```sh
cd /Users/shoom/IdeaProjects/cow-erc20-onchain-order && git add foundry.toml .gitignore .gitmodules package.json readme.md lib/forge-std && git commit -m "chore: bootstrap Foundry project"
```

---

## Task 2: Vendor shared CoW Swap files from ethflowcontract

These files are general CoW Swap building blocks with no ETH-specific behavior. Copied verbatim, license headers preserved (LGPL-3.0-or-later for CoW files, MIT for `IERC20`).

**Files to create:**
- `src/vendored/GPv2Order.sol`
- `src/vendored/GPv2EIP1271.sol`
- `src/vendored/IERC20.sol`
- `src/libraries/CoWSwapEip712.sol`
- `src/interfaces/ICoWSwapOnchainOrders.sol`
- `src/interfaces/ICoWSwapSettlement.sol`
- `src/mixins/CoWSwapOnchainOrders.sol`

- [ ] **Step 1: Create the directory structure**

```sh
cd /Users/shoom/IdeaProjects/cow-erc20-onchain-order && mkdir -p src/vendored src/libraries src/interfaces src/mixins test/helpers
```

- [ ] **Step 2: Copy each file**

```sh
SRC=/Users/shoom/IdeaProjects/ethflowcontract
DST=/Users/shoom/IdeaProjects/cow-erc20-onchain-order
cp "$SRC/src/vendored/GPv2Order.sol"          "$DST/src/vendored/GPv2Order.sol"
cp "$SRC/src/vendored/GPv2EIP1271.sol"        "$DST/src/vendored/GPv2EIP1271.sol"
cp "$SRC/src/vendored/IERC20.sol"             "$DST/src/vendored/IERC20.sol"
cp "$SRC/src/libraries/CoWSwapEip712.sol"     "$DST/src/libraries/CoWSwapEip712.sol"
cp "$SRC/src/interfaces/ICoWSwapOnchainOrders.sol" "$DST/src/interfaces/ICoWSwapOnchainOrders.sol"
cp "$SRC/src/interfaces/ICoWSwapSettlement.sol"    "$DST/src/interfaces/ICoWSwapSettlement.sol"
cp "$SRC/src/mixins/CoWSwapOnchainOrders.sol" "$DST/src/mixins/CoWSwapOnchainOrders.sol"
```

- [ ] **Step 3: Verify build still passes**

```sh
cd /Users/shoom/IdeaProjects/cow-erc20-onchain-order && forge build
```

Expected: `Compiler run successful!` — the vendored files compile against each other.

- [ ] **Step 4: Commit**

```sh
git add src/ && git commit -m "chore: vendor shared CoW Swap building blocks from ethflowcontract"
```

---

## Task 3: SafeERC20 vendored helper

TDD: tests first.

**Files:**
- Create: `src/vendored/SafeERC20.sol`
- Test: `test/SafeERC20.t.sol`
- Test helpers: `test/helpers/MockERC20.sol`, `test/helpers/MockERC20NoReturn.sol`, `test/helpers/MockERC20FoT.sol`

- [ ] **Step 1: Add minimal `MockERC20` test helper**

Path: `test/helpers/MockERC20.sol`

```solidity
// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "../../src/vendored/IERC20.sol";

/// @dev Minimal standard ERC-20 used by tests. Returns true from approve/transfer/transferFrom.
contract MockERC20 is IERC20 {
    string public name = "Mock";
    string public symbol = "MOCK";
    uint8 public constant decimals = 18;

    uint256 public override totalSupply;
    mapping(address => uint256) public override balanceOf;
    mapping(address => mapping(address => uint256)) public override allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external override returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external override returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external override returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}
```

- [ ] **Step 2: Add `MockERC20NoReturn` test helper (USDT-style)**

Path: `test/helpers/MockERC20NoReturn.sol`

```solidity
// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

/// @dev USDT-style: transfer/transferFrom/approve return no data.
///      Uses inline assembly to return zero-length bytes.
contract MockERC20NoReturn {
    string public name = "Mock-NoReturn";
    string public symbol = "MOCKN";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        assembly { return(0, 0) }
    }

    function transfer(address to, uint256 amount) external {
        _transfer(msg.sender, to, amount);
        assembly { return(0, 0) }
    }

    function transferFrom(address from, address to, uint256 amount) external {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        assembly { return(0, 0) }
    }

    function _transfer(address from, address to, uint256 amount) internal {
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
    }
}
```

- [ ] **Step 3: Add `MockERC20FoT` test helper (fee-on-transfer)**

Path: `test/helpers/MockERC20FoT.sol`

```solidity
// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "../../src/vendored/IERC20.sol";

/// @dev Deflationary token: every transfer burns 1 wei.
contract MockERC20FoT is IERC20 {
    string public name = "Mock-FoT";
    string public symbol = "MOCKF";
    uint8 public constant decimals = 18;

    uint256 public override totalSupply;
    mapping(address => uint256) public override balanceOf;
    mapping(address => mapping(address => uint256)) public override allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external override returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external override returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external override returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        uint256 sent = amount > 0 ? amount - 1 : 0; // burns 1 wei
        balanceOf[from] -= amount;
        balanceOf[to] += sent;
        totalSupply -= (amount - sent);
        emit Transfer(from, to, sent);
    }
}
```

- [ ] **Step 4: Write failing tests for `SafeERC20`**

Path: `test/SafeERC20.t.sol`

```solidity
// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "forge-std/Test.sol";
import "../src/vendored/SafeERC20.sol";
import "../src/vendored/IERC20.sol";
import "./helpers/MockERC20.sol";
import "./helpers/MockERC20NoReturn.sol";

contract SafeERC20Test is Test {
    using SafeERC20 for IERC20;

    address constant SPENDER = address(0xBEEF);
    address constant RECIPIENT = address(0xCAFE);

    function test_standardErc20_transferFrom_succeeds() public {
        MockERC20 token = new MockERC20();
        token.mint(address(this), 100);
        token.approve(address(this), 100);
        IERC20(address(token)).safeTransferFrom(address(this), RECIPIENT, 100);
        assertEq(token.balanceOf(RECIPIENT), 100);
    }

    function test_standardErc20_transfer_succeeds() public {
        MockERC20 token = new MockERC20();
        token.mint(address(this), 100);
        IERC20(address(token)).safeTransfer(RECIPIENT, 100);
        assertEq(token.balanceOf(RECIPIENT), 100);
    }

    function test_standardErc20_approve_succeeds() public {
        MockERC20 token = new MockERC20();
        IERC20(address(token)).safeApprove(SPENDER, 100);
        assertEq(token.allowance(address(this), SPENDER), 100);
    }

    function test_noReturnErc20_transferFrom_succeeds() public {
        MockERC20NoReturn token = new MockERC20NoReturn();
        token.mint(address(this), 100);
        token.approve(address(this), 100);
        IERC20(address(token)).safeTransferFrom(address(this), RECIPIENT, 100);
        assertEq(token.balanceOf(RECIPIENT), 100);
    }

    function test_noReturnErc20_approve_succeeds() public {
        MockERC20NoReturn token = new MockERC20NoReturn();
        IERC20(address(token)).safeApprove(SPENDER, 100);
        assertEq(token.allowance(address(this), SPENDER), 100);
    }

    function test_callAgainstEOA_reverts() public {
        // address(0xDEAD) has no code.
        vm.expectRevert(abi.encodeWithSelector(SafeERC20.SafeERC20FailedOperation.selector, address(0xDEAD)));
        IERC20(address(0xDEAD)).safeTransfer(RECIPIENT, 100);
    }

    function test_returnFalse_reverts() public {
        // A token whose `transfer` returns false should revert via SafeERC20.
        FalseReturningToken token = new FalseReturningToken();
        vm.expectRevert(abi.encodeWithSelector(SafeERC20.SafeERC20FailedOperation.selector, address(token)));
        IERC20(address(token)).safeTransfer(RECIPIENT, 100);
    }
}

/// @dev Test-only token whose transfer returns `false`.
contract FalseReturningToken {
    function transfer(address, uint256) external pure returns (bool) {
        return false;
    }
    function transferFrom(address, address, uint256) external pure returns (bool) {
        return false;
    }
    function approve(address, uint256) external pure returns (bool) {
        return false;
    }
}
```

- [ ] **Step 5: Verify the tests fail to compile (SafeERC20 doesn't exist yet)**

Run:
```sh
cd /Users/shoom/IdeaProjects/cow-erc20-onchain-order && forge test
```

Expected: compile error — `Source "src/vendored/SafeERC20.sol" not found`.

- [ ] **Step 6: Implement `SafeERC20`**

Path: `src/vendored/SafeERC20.sol`

```solidity
// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "./IERC20.sol";

/// @title Minimal SafeERC20
/// @dev Vendored, dependency-free helper. Tolerates ERC-20s that return no data
///      (e.g. USDT) and requires the target to contain code.
library SafeERC20 {
    error SafeERC20FailedOperation(address token);

    function safeTransfer(IERC20 token, address to, uint256 value) internal {
        _callOptionalReturn(token, abi.encodeWithSelector(IERC20.transfer.selector, to, value));
    }

    function safeTransferFrom(IERC20 token, address from, address to, uint256 value) internal {
        _callOptionalReturn(token, abi.encodeWithSelector(IERC20.transferFrom.selector, from, to, value));
    }

    function safeApprove(IERC20 token, address spender, uint256 value) internal {
        _callOptionalReturn(token, abi.encodeWithSelector(IERC20.approve.selector, spender, value));
    }

    function _callOptionalReturn(IERC20 token, bytes memory data) private {
        if (address(token).code.length == 0) {
            revert SafeERC20FailedOperation(address(token));
        }
        // solhint-disable-next-line avoid-low-level-calls
        (bool ok, bytes memory ret) = address(token).call(data);
        if (!ok) {
            revert SafeERC20FailedOperation(address(token));
        }
        if (ret.length != 0 && !abi.decode(ret, (bool))) {
            revert SafeERC20FailedOperation(address(token));
        }
    }
}
```

Note: `abi.encodeWithSelector` is used instead of `abi.encodeCall` for compatibility with solc 0.8.16.

- [ ] **Step 7: Run tests, expect pass**

```sh
forge test --match-contract SafeERC20Test -vv
```

Expected: 7 tests pass.

- [ ] **Step 8: Commit**

```sh
git add src/vendored/SafeERC20.sol test/SafeERC20.t.sol test/helpers/MockERC20.sol test/helpers/MockERC20NoReturn.sol test/helpers/MockERC20FoT.sol && git commit -m "feat: add vendored SafeERC20 with USDT-style tolerance"
```

---

## Task 4: `Erc20FlowOrder` library

**Files:**
- Create: `src/libraries/Erc20FlowOrder.sol`
- Test: `test/Erc20FlowOrder.t.sol`

- [ ] **Step 1: Write failing tests**

Path: `test/Erc20FlowOrder.t.sol`

```solidity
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
        Erc20FlowOrder.toCoWSwapOrder(order);
    }

    function test_constants() public {
        assertEq(Erc20FlowOrder.NO_OWNER, address(0));
        assertEq(Erc20FlowOrder.INVALIDATED_OWNER, address(type(uint160).max));
    }
}
```

- [ ] **Step 2: Run tests, expect compile failure**

```sh
forge test --match-contract Erc20FlowOrderTest
```

Expected: compile error — `Source "src/libraries/Erc20FlowOrder.sol" not found`.

- [ ] **Step 3: Implement `Erc20FlowOrder`**

Path: `src/libraries/Erc20FlowOrder.sol`

```solidity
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
```

- [ ] **Step 4: Run tests, expect pass**

```sh
forge test --match-contract Erc20FlowOrderTest -vv
```

Expected: 4 tests pass.

- [ ] **Step 5: Commit**

```sh
git add src/libraries/Erc20FlowOrder.sol test/Erc20FlowOrder.t.sol && git commit -m "feat: add Erc20FlowOrder library"
```

---

## Task 5: `ICoWSwapErc20Flow` interface

**Files:**
- Create: `src/interfaces/ICoWSwapErc20Flow.sol`

This task has no behavior to test on its own — the interface gets exercised by Task 7+ tests. It's still committed separately for clarity.

- [ ] **Step 1: Create the interface**

Path: `src/interfaces/ICoWSwapErc20Flow.sol`

```solidity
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
```

- [ ] **Step 2: Verify the interface compiles**

```sh
forge build
```

Expected: success.

- [ ] **Step 3: Commit**

```sh
git add src/interfaces/ICoWSwapErc20Flow.sol && git commit -m "feat: add ICoWSwapErc20Flow interface"
```

---

## Task 6: Test helpers — `MockSettlement`

**Files:**
- Create: `test/helpers/MockSettlement.sol`

This is a minimal `ICoWSwapSettlement` implementation that exposes a configurable `filledAmount` and a configurable `vaultRelayer` for use in the main contract tests.

- [ ] **Step 1: Create `MockSettlement`**

Path: `test/helpers/MockSettlement.sol`

```solidity
// SPDX-License-Identifier: LGPL-3.0-or-later
pragma solidity ^0.8;

import "../../src/interfaces/ICoWSwapSettlement.sol";

/// @dev Minimal mock of the CoW Swap settlement contract for tests.
contract MockSettlement is ICoWSwapSettlement {
    address public immutable _vaultRelayer;
    mapping(bytes => uint256) public _filled;

    constructor(address vaultRelayer_) {
        _vaultRelayer = vaultRelayer_;
    }

    function vaultRelayer() external view override returns (address) {
        return _vaultRelayer;
    }

    function filledAmount(bytes memory orderUid) external view override returns (uint256) {
        return _filled[orderUid];
    }

    /// @dev Test-only helper: set the filledAmount for a given orderUid.
    function setFilled(bytes memory orderUid, uint256 amount) external {
        _filled[orderUid] = amount;
    }
}
```

Note: `vaultRelayer()` and `filledAmount()` are declared `external` not-payable returning the value. The `ICoWSwapSettlement` interface declares them without `view` — Solidity allows overriding a non-view-non-pure interface function with a `view` implementation, so the `view` here is fine and helps tests that only read.

- [ ] **Step 2: Verify build**

```sh
forge build
```

Expected: success.

- [ ] **Step 3: Commit**

```sh
git add test/helpers/MockSettlement.sol && git commit -m "test: add MockSettlement helper"
```

---

## Task 7: `CoWSwapErc20Flow` — constructor & state

This is the first task that builds the main contract. We do it incrementally: stand up the constructor + immutables + storage; later tasks add `createOrder`, `isValidSignature`, and `invalidateOrder`.

**Files:**
- Create: `src/CoWSwapErc20Flow.sol`
- Test: `test/CoWSwapErc20Flow.t.sol`

- [ ] **Step 1: Write failing tests for construction**

Path: `test/CoWSwapErc20Flow.t.sol`

```solidity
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
```

- [ ] **Step 2: Run tests, expect compile failure**

```sh
forge test --match-contract CoWSwapErc20FlowConstructionTest
```

Expected: compile error — `Source "src/CoWSwapErc20Flow.sol" not found`.

- [ ] **Step 3: Implement the contract skeleton (constructor + state + isValidSignature)**

Path: `src/CoWSwapErc20Flow.sol`

```solidity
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

    // createOrder and invalidateOrder added in subsequent tasks.
}
```

- [ ] **Step 4: Run tests, expect pass**

```sh
forge test --match-contract CoWSwapErc20FlowConstructionTest -vv
```

Expected: 2 tests pass.

- [ ] **Step 5: Commit**

```sh
git add src/CoWSwapErc20Flow.sol test/CoWSwapErc20Flow.t.sol && git commit -m "feat: scaffold CoWSwapErc20Flow with constructor + isValidSignature"
```

---

## Task 8: `createOrder` — happy path

We add `createOrder` and verify a single successful creation. Subsequent tasks layer on validations.

**Files:**
- Modify: `src/CoWSwapErc20Flow.sol`
- Modify: `test/CoWSwapErc20Flow.t.sol`

- [ ] **Step 1: Add a base test contract with shared setup**

Append to `test/CoWSwapErc20Flow.t.sol`:

```solidity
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
```

- [ ] **Step 2: Write failing tests for createOrder happy path**

Append to `test/CoWSwapErc20Flow.t.sol`:

```solidity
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
```

Note: `GPv2EIP1271.MAGICVALUE` and `CoWSwapEip712` are already imported in the test file via the existing imports.

- [ ] **Step 3: Run tests, expect failure**

```sh
forge test --match-contract CoWSwapErc20FlowCreateOrderTest
```

Expected: failure — `createOrder` doesn't exist yet.

- [ ] **Step 4: Implement `createOrder`**

Edit `src/CoWSwapErc20Flow.sol`. Replace the comment `// createOrder and invalidateOrder added in subsequent tasks.` with:

```solidity
    /// @inheritdoc ICoWSwapErc20Flow
    function createOrder(Erc20FlowOrder.Data calldata order)
        external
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
```

- [ ] **Step 5: Run tests, expect pass**

```sh
forge test --match-contract CoWSwapErc20FlowCreateOrderTest -vv
```

Expected: 5 tests pass.

- [ ] **Step 6: Commit**

```sh
git add src/CoWSwapErc20Flow.sol test/CoWSwapErc20Flow.t.sol && git commit -m "feat: implement CoWSwapErc20Flow.createOrder"
```

---

## Task 9: `createOrder` — validations

Add four reverts: zero sellAmount, expired, receiver-zero, duplicate orderHash. All four are now hit by the existing implementation; we only need tests.

**Files:**
- Modify: `test/CoWSwapErc20Flow.t.sol`

- [ ] **Step 1: Write failing tests**

Append to `test/CoWSwapErc20Flow.t.sol`:

```solidity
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
```

- [ ] **Step 2: Run tests, expect pass (no impl change needed)**

```sh
forge test --match-contract CoWSwapErc20FlowCreateOrderValidationsTest -vv
```

Expected: 4 tests pass.

- [ ] **Step 3: Commit**

```sh
git add test/CoWSwapErc20Flow.t.sol && git commit -m "test: cover createOrder validation reverts"
```

---

## Task 10: `createOrder` — USDT-style success and FoT rejection

**Files:**
- Modify: `test/CoWSwapErc20Flow.t.sol`

- [ ] **Step 1: Write tests**

Append to `test/CoWSwapErc20Flow.t.sol`:

```solidity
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
```

The mock helpers and `IERC20` are already imported at the top of the file from Task 7.

- [ ] **Step 2: Run tests, expect pass**

```sh
forge test --match-contract CoWSwapErc20FlowTokenQuirksTest -vv
```

Expected: 2 tests pass.

- [ ] **Step 3: Commit**

```sh
git add test/CoWSwapErc20Flow.t.sol && git commit -m "test: cover USDT-style and FoT tokens"
```

---

## Task 11: `isValidSignature` — invalidated and expired cases

The happy path is covered in Task 8. Here we cover the remaining branches.

**Files:**
- Modify: `test/CoWSwapErc20Flow.t.sol`

- [ ] **Step 1: Write tests**

Append to `test/CoWSwapErc20Flow.t.sol`:

```solidity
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
```

- [ ] **Step 2: Run tests, expect pass**

```sh
forge test --match-contract CoWSwapErc20FlowIsValidSignatureTest -vv
```

Expected: 2 tests pass.

- [ ] **Step 3: Commit**

```sh
git add test/CoWSwapErc20Flow.t.sol && git commit -m "test: cover isValidSignature for unknown and expired orders"
```

---

## Task 12: `invalidateOrder` — owner cancels a tradable order

**Files:**
- Modify: `src/CoWSwapErc20Flow.sol`
- Modify: `test/CoWSwapErc20Flow.t.sol`

- [ ] **Step 1: Write failing tests**

Append to `test/CoWSwapErc20Flow.t.sol`:

```solidity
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
```

- [ ] **Step 2: Run tests, expect compile or revert failure**

```sh
forge test --match-contract CoWSwapErc20FlowInvalidateOrderTest
```

Expected: compile error — `invalidateOrder` doesn't exist yet.

- [ ] **Step 3: Implement `invalidateOrder` and `invalidateOrdersIgnoringNotAllowed`**

Edit `src/CoWSwapErc20Flow.sol`. Append inside the contract:

```solidity
    /// @inheritdoc ICoWSwapErc20Flow
    function invalidateOrdersIgnoringNotAllowed(
        Erc20FlowOrder.Data[] calldata orderArray
    ) external {
        for (uint256 i = 0; i < orderArray.length; i++) {
            _invalidateOrder(orderArray[i], false);
        }
    }

    /// @inheritdoc ICoWSwapErc20Flow
    function invalidateOrder(Erc20FlowOrder.Data calldata order) public {
        _invalidateOrder(order, true);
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
        // Underflow-safe: filled <= sellAmount, see _invalidateOrder docs in EthFlow for reasoning.
        uint256 refund;
        unchecked {
            refund = cowOrder.sellAmount - filled;
        }

        cowOrder.sellToken.safeTransfer(orderData.owner, refund);
    }
```

`OrderInvalidation` is inherited from `ICoWSwapOnchainOrders` (via the `CoWSwapOnchainOrders` mixin), so `emit OrderInvalidation(...)` compiles without an additional import.

- [ ] **Step 4: Run tests, expect pass**

```sh
forge test --match-contract CoWSwapErc20FlowInvalidateOrderTest -vv
```

Expected: 1 test passes.

- [ ] **Step 5: Commit**

```sh
git add src/CoWSwapErc20Flow.sol test/CoWSwapErc20Flow.t.sol && git commit -m "feat: implement invalidateOrder for tradable owner-cancel path"
```

---

## Task 13: `invalidateOrder` — expired refund by anyone, partial fill, errors

Now layer on the remaining cases: refund-after-expiry by a non-owner, partial fill accounting, and the error paths.

**Files:**
- Modify: `test/CoWSwapErc20Flow.t.sol`

The implementation already handles these — these are pure test additions.

- [ ] **Step 1: Write tests**

Append to `test/CoWSwapErc20Flow.t.sol`:

```solidity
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
```

- [ ] **Step 2: Run tests, expect pass (no impl change)**

```sh
forge test --match-contract CoWSwapErc20FlowInvalidateOrderExtraTest -vv
```

Expected: 6 tests pass.

- [ ] **Step 3: Run the full test suite to verify nothing regressed**

```sh
forge test -vv
```

Expected: all tests pass (this run covers SafeERC20, Erc20FlowOrder, and every CoWSwapErc20Flow test file).

- [ ] **Step 4: Commit**

```sh
git add test/CoWSwapErc20Flow.t.sol && git commit -m "test: cover invalidateOrder edge cases (expired refund, partial fill, error paths, batch)"
```

---

## Task 14: Final check — build, test, formatting

This task verifies the whole project is in a clean state.

- [ ] **Step 1: Build the project**

```sh
forge build --sizes
```

Expected: success; `CoWSwapErc20Flow` runtime size well under the 24 KiB limit.

- [ ] **Step 2: Run the full test suite**

```sh
forge test -vv
```

Expected: every test passes. Capture the count.

- [ ] **Step 3: (Optional) Run prettier and solhint**

```sh
yarn install --silent && yarn fmt && yarn lint
```

These are nice-to-have parity with `ethflowcontract`'s tooling. If `yarn` isn't installed, skip this step.

- [ ] **Step 4: Commit any formatting changes** (only if step 3 ran)

```sh
git add -u && git commit -m "chore: prettier formatting"
```

Skip if there's no diff.

---

## Done criteria

- Every checkbox above is checked.
- `forge test -vv` reports zero failures.
- The contract has zero `TODO`/`FIXME` markers.
- The interface matches `ICoWSwapErc20Flow` exactly.
- Spec section 4 (file layout) is reflected on disk under `src/` and `test/`.

## Out of scope (do **not** implement here)

- Deployment scripts (Foundry `script/Deploy.s.sol`, Cannon, network config).
- Sepolia/mainnet fork integration tests against a real CoW Swap settlement.
- A viem/TS client to call `createOrder` from offchain — that's the next deliverable after this contract ships.
