// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ApartmentEscrow} from "../src/ApartmentEscrow.sol";
import {ReservationNFT} from "../src/ReservationNFT.sol";

/// @notice A token that calls the receiver on every transfer (like ERC-777 / ERC-1363
///         hooks). This gives an attacker the same re-entrancy window that a plain
///         ETH `.call` gave in Lesson 7.
contract HookToken is ERC20 {
    mapping(address => bool) public hooked;

    constructor() ERC20("Hook Token", "HOOK") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function setHook(bool on) external {
        hooked[msg.sender] = on;
    }

    function _update(address from, address to, uint256 value) internal override {
        super._update(from, to, value);
        if (hooked[to]) Attacker(to).onTokenReceived();
    }
}

/// @notice Lesson 7's attacker, adapted: buys an apartment, then re-enters
///         `claimRefund` from the token hook to try to get paid twice.
contract Attacker {
    ApartmentEscrow public immutable escrow;
    HookToken public immutable token;
    uint256 public reentries;

    constructor(ApartmentEscrow _escrow, HookToken _token) {
        escrow = _escrow;
        token = _token;
    }

    function buy(uint256 unitId) external {
        token.approve(address(escrow), type(uint256).max);
        escrow.reserve(unitId);
        token.setHook(true);
    }

    function attack() external {
        escrow.claimRefund();
    }

    function onTokenReceived() external {
        if (reentries < 5) {
            reentries++;
            escrow.claimRefund(); // re-enter while the first refund is still running
        }
    }
}

contract ReentrancyTest is Test {
    HookToken internal token;
    ReservationNFT internal nft;
    ApartmentEscrow internal escrow;
    Attacker internal attacker;
    address internal nino = makeAddr("nino");

    function setUp() public {
        token = new HookToken();
        nft = new ReservationNFT();

        ApartmentEscrow.Config memory c;
        c.token = IERC20(address(token));
        c.nft = nft;
        c.developer = makeAddr("developer");
        c.inspector = makeAddr("inspector");
        c.goal = 250 ether; // only 200 will be sold → project fails → refunds open
        c.salesDeadline = block.timestamp + 1 days;
        c.reviewPeriod = 1 days;
        c.prices = new uint256[](3);
        c.prices[0] = 100 ether;
        c.prices[1] = 100 ether;
        c.prices[2] = 100 ether;
        c.stageBps = new uint16[](1);
        c.stageBps[0] = 10_000;
        c.stageDeadlines = new uint64[](1);
        c.stageDeadlines[0] = uint64(block.timestamp + 30 days);
        escrow = new ApartmentEscrow(c);
        nft.addProject(address(escrow));

        attacker = new Attacker(escrow, token);
        token.mint(address(attacker), 100 ether);
        attacker.buy(0);

        token.mint(nino, 100 ether);
        vm.startPrank(nino);
        token.approve(address(escrow), 100 ether);
        escrow.reserve(1);
        vm.stopPrank();

        vm.warp(c.salesDeadline + 1);
        escrow.closeSales(); // 200 < 250 goal → Failed
    }

    /// The re-entrant refund is stopped: the whole transaction reverts and
    /// honest Nino's 100 tGEL stays safe.
    function test_Reentrancy_OnClaimRefund_IsBlocked() public {
        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        attacker.attack();

        assertEq(token.balanceOf(address(escrow)), 200 ether);
        assertFalse(escrow.refunded(address(attacker)));
    }

    /// Without the hook trick, the attacker gets exactly its own share, once.
    function test_Attacker_GetsOnlyItsOwnShare() public {
        vm.prank(address(attacker));
        token.setHook(false);
        attacker.attack();
        assertEq(token.balanceOf(address(attacker)), 100 ether);

        vm.prank(nino);
        escrow.claimRefund();
        assertEq(token.balanceOf(nino), 100 ether);
        assertEq(token.balanceOf(address(escrow)), 0);
    }
}
