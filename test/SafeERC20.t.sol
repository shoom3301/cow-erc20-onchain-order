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
        // address(0xDEAD) has no code. Routed through an external wrapper so
        // vm.expectRevert sees the revert at a lower call depth than the cheatcode.
        vm.expectRevert(abi.encodeWithSelector(SafeERC20.SafeERC20FailedOperation.selector, address(0xDEAD)));
        this.externalSafeTransfer(IERC20(address(0xDEAD)), RECIPIENT, 100);
    }

    function test_returnFalse_reverts() public {
        // A token whose `transfer` returns false should revert via SafeERC20.
        FalseReturningToken token = new FalseReturningToken();
        vm.expectRevert(abi.encodeWithSelector(SafeERC20.SafeERC20FailedOperation.selector, address(token)));
        this.externalSafeTransfer(IERC20(address(token)), RECIPIENT, 100);
    }

    /// @dev Test wrapper: library functions are inlined, so without an external
    ///      hop `vm.expectRevert` won't catch the revert (it must happen at a
    ///      lower call depth than the cheatcode).
    function externalSafeTransfer(IERC20 token, address to, uint256 value) external {
        token.safeTransfer(to, value);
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
