// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {Test, console2} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ApartmentEscrow} from "../src/ApartmentEscrow.sol";
import {ReservationNFT} from "../src/ReservationNFT.sol";
import {TestGEL} from "../src/TestGEL.sol";

/// @notice The fuzzer calls these actions in random order with random inputs.
/// @dev Lesson 11 roadmap item: "Invariants are the next step" after fuzzing.
contract Handler is Test {
    ApartmentEscrow public escrow;
    TestGEL public gel;
    address public developer;
    address public inspector;
    address[] public buyers;

    // Ghost counters: prove the fuzzer really reaches every phase.
    uint256 public reservations;
    uint256 public releases;
    uint256 public rejections;
    uint256 public refunds;
    uint256 public completions;
    uint256 public failures;

    constructor(ApartmentEscrow _escrow, TestGEL _gel, address _developer, address _inspector) {
        escrow = _escrow;
        gel = _gel;
        developer = _developer;
        inspector = _inspector;
        buyers.push(makeAddr("nino"));
        buyers.push(makeAddr("giorgi"));
        buyers.push(makeAddr("ana"));
    }

    function _buyer(uint256 seed) internal view returns (address) {
        return buyers[seed % buyers.length];
    }

    // No try/catch: with fail_on_revert = false a reverted action is simply
    // rolled back, and `show_metrics` reports calls vs reverts per action.

    function reserve(uint256 buyerSeed, uint256 unitSeed) external {
        address buyer = _buyer(buyerSeed);
        uint256 unitId = unitSeed % escrow.unitCount();
        uint256 price = escrow.priceOf(unitId);
        deal(address(gel), buyer, price);
        vm.startPrank(buyer);
        gel.approve(address(escrow), price);
        escrow.reserve(unitId);
        vm.stopPrank();
        reservations++;
    }

    function closeSales() external {
        escrow.closeSales();
        if (escrow.state() == ApartmentEscrow.State.Failed) failures++;
    }

    function approveStage(bytes32 report) external {
        vm.prank(inspector);
        escrow.approveStage(report);
    }

    function object(uint256 buyerSeed) external {
        vm.prank(_buyer(buyerSeed));
        escrow.object();
        if (escrow.stage(escrow.currentStage()).status == ApartmentEscrow.StageStatus.Pending) rejections++;
    }

    function releaseStage() external {
        escrow.releaseStage();
        releases++;
        if (escrow.state() == ApartmentEscrow.State.Completed) completions++;
    }

    function withdraw() external {
        vm.prank(developer);
        escrow.withdraw();
    }

    function markFailed() external {
        escrow.markFailed();
        failures++;
    }

    function claimRefund(uint256 buyerSeed) external {
        vm.prank(_buyer(buyerSeed));
        escrow.claimRefund();
        refunds++;
    }

    function passTime(uint256 secs) external {
        vm.warp(block.timestamp + bound(secs, 1 hours, 3 days));
    }
}

contract InvariantTest is Test {
    TestGEL internal gel;
    ReservationNFT internal nft;
    ApartmentEscrow internal escrow;
    Handler internal handler;

    function setUp() public {
        gel = new TestGEL();
        nft = new ReservationNFT();

        ApartmentEscrow.Config memory c;
        c.token = IERC20(address(gel));
        c.nft = nft;
        c.developer = makeAddr("developer");
        c.inspector = makeAddr("inspector");
        c.salesDeadline = block.timestamp + 2 days;
        c.reviewPeriod = 1 days;
        c.prices = new uint256[](6);
        for (uint256 i; i < 6; ++i) {
            c.prices[i] = (100_000 + i * 17_333) * 1 ether;
        }
        c.goal = 250_000 ether;
        c.stageBps = new uint16[](4);
        c.stageBps[0] = 2_000;
        c.stageBps[1] = 3_000;
        c.stageBps[2] = 3_000;
        c.stageBps[3] = 2_000;
        c.stageDeadlines = new uint64[](4);
        for (uint256 i; i < 4; ++i) {
            c.stageDeadlines[i] = uint64(c.salesDeadline + (i + 1) * 5 days);
        }
        escrow = new ApartmentEscrow(c);
        nft.addProject(address(escrow));

        handler = new Handler(escrow, gel, c.developer, c.inspector);
        // Start every run with the goal already met (Nino, Giorgi, Ana each own one
        // apartment), so the random calls spend their time on building, objections,
        // releases, failure and refunds instead of an empty sale.
        handler.reserve(0, 0);
        handler.reserve(1, 1);
        handler.reserve(2, 2);
        targetContract(address(handler));
    }

    /// Prints how far the random runs got (forge test --mt afterInvariant -vv).
    function afterInvariant() public view {
        console2.log("reservations", handler.reservations(), "releases", handler.releases());
        console2.log("rejections", handler.rejections(), "refunds", handler.refunds());
        console2.log("completions", handler.completions(), "failures", handler.failures());
    }

    /// Every token in the contract is accounted for: nothing appears or vanishes.
    function invariant_BalanceMatchesBooks() public view {
        assertEq(
            gel.balanceOf(address(escrow)), escrow.totalDeposits() - escrow.withdrawn() - escrow.refundedTotal()
        );
    }

    /// The developer can never take more than the stages actually released,
    /// and never more than buyers paid in.
    function invariant_DeveloperNeverOverpaid() public view {
        assertLe(escrow.withdrawn(), escrow.released());
        assertLe(escrow.released(), escrow.totalDeposits());
    }

    /// Refunds never exceed the money that was locked when the project failed.
    function invariant_RefundsNeverExceedPool() public view {
        assertLe(escrow.refundedTotal(), escrow.refundPool());
    }

    /// Completed means the developer earned exactly 100%; Failed means the
    /// pool is exactly what was not released.
    function invariant_TerminalStatesConsistent() public view {
        ApartmentEscrow.State s = escrow.state();
        if (s == ApartmentEscrow.State.Completed) {
            assertEq(escrow.released(), escrow.totalDeposits());
        }
        if (s == ApartmentEscrow.State.Failed) {
            assertEq(escrow.refundPool(), escrow.totalDeposits() - escrow.released());
        }
    }
}
