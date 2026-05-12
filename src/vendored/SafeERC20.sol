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
