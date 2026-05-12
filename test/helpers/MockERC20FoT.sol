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
