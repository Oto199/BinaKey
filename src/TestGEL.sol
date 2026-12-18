// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title TestGEL — a lari-priced TEST token for the demo
/// @notice Stand-in for a lari stablecoin. Anyone can mint from the faucet.
/// @dev TESTNET ONLY. Open minting makes it worthless by design.
///      Lesson 8: we inherit the audited OpenZeppelin ERC-20 and add nothing risky.
contract TestGEL is ERC20 {
    /// @notice How much one faucet call gives: enough for one apartment.
    uint256 public constant FAUCET_AMOUNT = 250_000 ether;

    constructor() ERC20("Test Lari", "tGEL") {}

    /// @notice Mint test lari to yourself.
    function faucet() external {
        _mint(msg.sender, FAUCET_AMOUNT);
    }
}
