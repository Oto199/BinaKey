// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ApartmentEscrow} from "../src/ApartmentEscrow.sol";
import {ReservationNFT} from "../src/ReservationNFT.sol";
import {TestGEL} from "../src/TestGEL.sol";

/// @notice Shared setup: one building, 4 apartments, 4 stages.
/// @dev Lesson 6: named actors with makeAddr, a fresh deployment for every test.
abstract contract BaseTest is Test {
    TestGEL internal gel;
    ReservationNFT internal nft;
    ApartmentEscrow internal escrow;

    address internal developer = makeAddr("developer");
    address internal inspector = makeAddr("inspector");
    address internal nino = makeAddr("nino");
    address internal giorgi = makeAddr("giorgi");
    address internal ana = makeAddr("ana");
    address internal luka = makeAddr("luka");

    uint256 internal constant REVIEW = 3 days;
    uint256 internal salesDeadline;

    // Apartments 0..3. Nino, Giorgi, Ana buy 0..2 → 400,000 tGEL. Goal 300,000.
    uint256 internal constant P0 = 120_000 ether;
    uint256 internal constant P1 = 130_000 ether;
    uint256 internal constant P2 = 150_000 ether;
    uint256 internal constant P3 = 100_000 ether;
    uint256 internal constant GOAL = 300_000 ether;

    function setUp() public virtual {
        gel = new TestGEL();
        nft = new ReservationNFT();
        salesDeadline = block.timestamp + 7 days;
        escrow = new ApartmentEscrow(_config());
        nft.addProject(address(escrow));
    }

    function _config() internal view returns (ApartmentEscrow.Config memory c) {
        c.token = IERC20(address(gel));
        c.nft = nft;
        c.developer = developer;
        c.inspector = inspector;
        c.goal = GOAL;
        c.salesDeadline = salesDeadline;
        c.reviewPeriod = REVIEW;
        c.prices = new uint256[](4);
        c.prices[0] = P0;
        c.prices[1] = P1;
        c.prices[2] = P2;
        c.prices[3] = P3;
        // Foundation 20%, frame 30%, roof & facade 30%, keys 20%
        c.stageBps = new uint16[](4);
        c.stageBps[0] = 2_000;
        c.stageBps[1] = 3_000;
        c.stageBps[2] = 3_000;
        c.stageBps[3] = 2_000;
        c.stageDeadlines = new uint64[](4);
        c.stageDeadlines[0] = uint64(salesDeadline + 30 days);
        c.stageDeadlines[1] = uint64(salesDeadline + 60 days);
        c.stageDeadlines[2] = uint64(salesDeadline + 90 days);
        c.stageDeadlines[3] = uint64(salesDeadline + 120 days);
    }

    // --- helpers -------------------------------------------------------------

    function _reserve(address buyer, uint256 unitId) internal {
        uint256 price = escrow.priceOf(unitId);
        deal(address(gel), buyer, gel.balanceOf(buyer) + price);
        vm.startPrank(buyer);
        gel.approve(address(escrow), price);
        escrow.reserve(unitId);
        vm.stopPrank();
    }

    /// @dev Nino, Giorgi and Ana reserve, the sale closes, building starts.
    function _sellAndBuild() internal {
        _reserve(nino, 0);
        _reserve(giorgi, 1);
        _reserve(ana, 2);
        vm.warp(salesDeadline + 1);
        escrow.closeSales();
    }

    /// @dev Inspector approves the current stage, nobody objects, it is released.
    function _approveAndRelease() internal {
        bytes32 report = keccak256(abi.encode("report", escrow.currentStage()));
        vm.prank(inspector); // prank only the next call, so compute the report first
        escrow.approveStage(report);
        vm.warp(block.timestamp + REVIEW);
        escrow.releaseStage();
    }

    function _total() internal pure returns (uint256) {
        return P0 + P1 + P2;
    }
}
