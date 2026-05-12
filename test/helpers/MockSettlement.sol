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
