// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {BaseTest} from "./Base.t.sol";
import {ApartmentEscrow} from "../src/ApartmentEscrow.sol";
import {ReservationNFT} from "../src/ReservationNFT.sol";

/// @title ApartmentEscrow tests — happy paths AND reverts (Lesson 6)
/// @dev forge test -vvv   |   forge test --gas-report
contract ApartmentEscrowTest is BaseTest {
    // =========================================================================
    // Constructor: every bad configuration reverts ("what if goal == 0?")
    // =========================================================================

    function test_Constructor_Reverts_OnZeroGoal() public {
        ApartmentEscrow.Config memory c = _config();
        c.goal = 0;
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.BadGoal.selector, 0, P0 + P1 + P2 + P3));
        new ApartmentEscrow(c);
    }

    function test_Constructor_Reverts_OnGoalAboveAllPrices() public {
        ApartmentEscrow.Config memory c = _config();
        c.goal = P0 + P1 + P2 + P3 + 1;
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.BadGoal.selector, c.goal, P0 + P1 + P2 + P3));
        new ApartmentEscrow(c);
    }

    function test_Constructor_Reverts_WhenStagesDontSumTo100() public {
        ApartmentEscrow.Config memory c = _config();
        c.stageBps[3] = 1_999;
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.StagesMustSum.selector, 9_999));
        new ApartmentEscrow(c);
    }

    function test_Constructor_Reverts_OnUnorderedDeadlines() public {
        ApartmentEscrow.Config memory c = _config();
        c.stageDeadlines[2] = c.stageDeadlines[1];
        vm.expectRevert(ApartmentEscrow.BadDeadlines.selector);
        new ApartmentEscrow(c);
    }

    function test_Constructor_Reverts_WhenDeveloperIsInspector() public {
        ApartmentEscrow.Config memory c = _config();
        c.inspector = developer;
        vm.expectRevert(ApartmentEscrow.SameParty.selector);
        new ApartmentEscrow(c);
    }

    function test_Constructor_Reverts_OnZeroPrice() public {
        ApartmentEscrow.Config memory c = _config();
        c.prices[1] = 0;
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.ZeroPrice.selector, 1));
        new ApartmentEscrow(c);
    }

    function test_Constructor_Reverts_OnNoUnits() public {
        ApartmentEscrow.Config memory c = _config();
        c.prices = new uint256[](0);
        vm.expectRevert(ApartmentEscrow.NoUnits.selector);
        new ApartmentEscrow(c);
    }

    function test_Constructor_Reverts_OnZeroAddress() public {
        ApartmentEscrow.Config memory c = _config();
        c.inspector = address(0);
        vm.expectRevert(ApartmentEscrow.ZeroAddress.selector);
        new ApartmentEscrow(c);
    }

    // =========================================================================
    // 1. Selling
    // =========================================================================

    function test_Reserve_RecordsDepositAndMintsNFT() public {
        _reserve(nino, 0);

        assertEq(escrow.buyerOf(0), nino);
        assertEq(escrow.deposits(nino), P0);
        assertEq(escrow.totalDeposits(), P0);
        assertEq(gel.balanceOf(address(escrow)), P0);
        assertEq(gel.balanceOf(nino), 0);

        uint256 id = nft.tokenIdFor(address(escrow), 0);
        assertEq(id, uint256(keccak256(abi.encode(address(escrow), uint256(0)))));
        assertEq(nft.ownerOf(id), nino);
        assertEq(nft.projectOf(id), address(escrow));
        assertEq(nft.unitOf(id), 0);
    }

    function test_Reserve_BuyerCanReserveTwoUnits() public {
        _reserve(nino, 0);
        _reserve(nino, 3);
        assertEq(escrow.deposits(nino), P0 + P3);
        assertEq(nft.balanceOf(nino), 2);
    }

    function test_Reserve_EmitsEvent() public {
        deal(address(gel), nino, P0);
        vm.prank(nino);
        gel.approve(address(escrow), P0);

        vm.expectEmit(true, true, false, true, address(escrow));
        emit ApartmentEscrow.Reserved(nino, 0, P0, nft.tokenIdFor(address(escrow), 0));
        vm.prank(nino);
        escrow.reserve(0);
    }

    function test_Reserve_Reverts_WhenUnitTaken() public {
        _reserve(nino, 0);
        deal(address(gel), giorgi, P0);
        vm.startPrank(giorgi);
        gel.approve(address(escrow), P0);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.UnitTaken.selector, 0, nino));
        escrow.reserve(0);
        vm.stopPrank();
    }

    function test_Reserve_Reverts_OnUnknownUnit() public {
        vm.prank(nino);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.UnknownUnit.selector, 4));
        escrow.reserve(4);
    }

    function test_Reserve_Reverts_AfterSalesDeadline() public {
        vm.warp(salesDeadline + 1);
        vm.prank(nino);
        vm.expectRevert(ApartmentEscrow.SalesClosed.selector);
        escrow.reserve(0);
    }

    function test_Reserve_Reverts_WithoutApproval() public {
        deal(address(gel), nino, P0);
        vm.prank(nino);
        vm.expectRevert(); // ERC20InsufficientAllowance from OpenZeppelin
        escrow.reserve(0);
    }

    function test_Reserve_Reverts_ForDeveloperAndInspector() public {
        vm.prank(developer);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.PartyCannotBuy.selector, developer));
        escrow.reserve(0);

        vm.prank(inspector);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.PartyCannotBuy.selector, inspector));
        escrow.reserve(0);
    }

    function test_CloseSales_Reverts_WhileOpenAndNotSoldOut() public {
        _reserve(nino, 0);
        vm.expectRevert(ApartmentEscrow.SalesStillOpen.selector);
        escrow.closeSales();
    }

    function test_CloseSales_StartsBuilding_WhenGoalMet() public {
        _sellAndBuild();
        assertEq(uint8(escrow.state()), uint8(ApartmentEscrow.State.Building));
    }

    function test_CloseSales_EarlyWhenSoldOut() public {
        _reserve(nino, 0);
        _reserve(giorgi, 1);
        _reserve(ana, 2);
        _reserve(luka, 3);
        escrow.closeSales(); // before the deadline: every apartment is sold
        assertEq(uint8(escrow.state()), uint8(ApartmentEscrow.State.Building));
    }

    function test_CloseSales_FailsAndRefunds100_WhenGoalMissed() public {
        _reserve(nino, 0); // 120k < 300k goal
        vm.warp(salesDeadline + 1);
        escrow.closeSales();

        assertEq(uint8(escrow.state()), uint8(ApartmentEscrow.State.Failed));
        vm.prank(nino);
        escrow.claimRefund();
        assertEq(gel.balanceOf(nino), P0); // 100% back
    }

    // =========================================================================
    // NFT: soulbound, allowlist, ERC-165
    // =========================================================================

    function test_NFT_IsSoulbound() public {
        _reserve(nino, 0);
        uint256 id = nft.tokenIdFor(address(escrow), 0);
        vm.prank(nino);
        vm.expectRevert(abi.encodeWithSelector(ReservationNFT.Soulbound.selector, id));
        nft.transferFrom(nino, giorgi, id);
    }

    function test_NFT_OnlyProjectsCanMint() public {
        vm.prank(nino);
        vm.expectRevert(abi.encodeWithSelector(ReservationNFT.NotAProject.selector, nino));
        nft.mint(nino, 0);
    }

    function test_NFT_AddProject_Rejects_NonEscrow() public {
        // An EOA (or any contract without the interface) is refused: Lesson 8 ERC-165.
        vm.expectRevert(abi.encodeWithSelector(ReservationNFT.NotAnApartmentEscrow.selector, nino));
        nft.addProject(nino);
    }

    function test_NFT_AddProject_OnlyOwner() public {
        vm.prank(nino);
        vm.expectRevert();
        nft.addProject(address(escrow));
    }

    // =========================================================================
    // 2. Building: approve → objection window → release → withdraw
    // =========================================================================

    function test_ApproveStage_OpensReview() public {
        _sellAndBuild();
        bytes32 report = keccak256("foundation-report.pdf");
        vm.prank(inspector);
        escrow.approveStage(report);

        ApartmentEscrow.Stage memory s = escrow.stage(0);
        assertEq(uint8(s.status), uint8(ApartmentEscrow.StageStatus.UnderReview));
        assertEq(s.reportHash, report);
        assertEq(s.round, 1);
        assertEq(s.reviewEnds, block.timestamp + REVIEW);
    }

    function test_ApproveStage_Reverts_ForNonInspector() public {
        _sellAndBuild();
        vm.prank(developer);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.NotInspector.selector, developer));
        escrow.approveStage(keccak256("x"));
    }

    function test_ApproveStage_Reverts_OnEmptyReport() public {
        _sellAndBuild();
        vm.prank(inspector);
        vm.expectRevert(ApartmentEscrow.EmptyReport.selector);
        escrow.approveStage(bytes32(0));
    }

    function test_ApproveStage_Reverts_AfterDeadline() public {
        _sellAndBuild();
        uint256 deadline = escrow.stage(0).deadline;
        vm.warp(deadline + 1);
        vm.prank(inspector);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.StageDeadlinePassed.selector, 0, deadline));
        escrow.approveStage(keccak256("late"));
    }

    function test_ApproveStage_Reverts_WhileSelling() public {
        vm.prank(inspector);
        vm.expectRevert(
            abi.encodeWithSelector(
                ApartmentEscrow.WrongState.selector, ApartmentEscrow.State.Building, ApartmentEscrow.State.Selling
            )
        );
        escrow.approveStage(keccak256("x"));
    }

    function test_ReleaseStage_Reverts_BeforeReviewEnds() public {
        _sellAndBuild();
        vm.prank(inspector);
        escrow.approveStage(keccak256("r"));
        uint256 ends = escrow.stage(0).reviewEnds;
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.ReviewOpen.selector, ends));
        escrow.releaseStage();
    }

    function test_ReleaseStage_Reverts_WithoutApproval() public {
        _sellAndBuild();
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.StageNotUnderReview.selector, 0));
        escrow.releaseStage();
    }

    function test_Release_Pays20Percent_ThenDeveloperWithdraws() public {
        _sellAndBuild();
        _approveAndRelease();

        uint256 expected = (_total() * 2_000) / 10_000; // foundation: 20%
        assertEq(escrow.released(), expected);
        assertEq(escrow.withdrawable(), expected);
        assertEq(escrow.currentStage(), 1);

        vm.prank(developer);
        escrow.withdraw();
        assertEq(gel.balanceOf(developer), expected);
        assertEq(gel.balanceOf(address(escrow)), _total() - expected);
    }

    function test_Withdraw_Reverts_ForNonDeveloper() public {
        _sellAndBuild();
        _approveAndRelease();
        vm.prank(nino);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.NotDeveloper.selector, nino));
        escrow.withdraw();
    }

    function test_Withdraw_Reverts_WhenNothingNew() public {
        _sellAndBuild();
        _approveAndRelease();
        vm.startPrank(developer);
        escrow.withdraw();
        vm.expectRevert(ApartmentEscrow.NothingToWithdraw.selector);
        escrow.withdraw();
        vm.stopPrank();
    }

    function test_HappyPath_AllStages_Completed() public {
        _sellAndBuild();
        for (uint256 i; i < 4; ++i) {
            _approveAndRelease();
        }
        assertEq(uint8(escrow.state()), uint8(ApartmentEscrow.State.Completed));
        assertEq(escrow.released(), _total());

        vm.prank(developer);
        escrow.withdraw();
        assertEq(gel.balanceOf(developer), _total());
        assertEq(gel.balanceOf(address(escrow)), 0);
    }

    // =========================================================================
    // Buyer veto
    // =========================================================================

    function test_Object_MajorityRejectsApproval() public {
        _sellAndBuild();
        vm.prank(inspector);
        escrow.approveStage(keccak256("fake frame report"));

        // Giorgi (130k) + Ana (150k) = 280k of 400k ≥ 50% → rejected
        vm.prank(giorgi);
        escrow.object();
        vm.expectEmit(true, false, false, true, address(escrow));
        emit ApartmentEscrow.StageRejected(0, 1, P1 + P2);
        vm.prank(ana);
        escrow.object();

        assertEq(uint8(escrow.stage(0).status), uint8(ApartmentEscrow.StageStatus.Pending));
        vm.warp(block.timestamp + REVIEW);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.StageNotUnderReview.selector, 0));
        escrow.releaseStage(); // no money moves
        assertEq(escrow.released(), 0);
    }

    function test_Object_MinorityCannotBlock() public {
        _sellAndBuild();
        vm.prank(inspector);
        escrow.approveStage(keccak256("real report"));
        vm.prank(nino); // 120k of 400k = 30%
        escrow.object();

        vm.warp(block.timestamp + REVIEW);
        escrow.releaseStage();
        assertGt(escrow.released(), 0);
    }

    function test_Object_Reverts_ForNonBuyer() public {
        _sellAndBuild();
        vm.prank(inspector);
        escrow.approveStage(keccak256("r"));
        vm.prank(luka);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.NotABuyer.selector, luka));
        escrow.object();
    }

    function test_Object_Reverts_WhenObjectingTwice() public {
        _sellAndBuild();
        vm.prank(inspector);
        escrow.approveStage(keccak256("r"));
        vm.startPrank(nino);
        escrow.object();
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.AlreadyObjected.selector, nino));
        escrow.object();
        vm.stopPrank();
    }

    function test_Object_Reverts_AfterReviewWindow() public {
        _sellAndBuild();
        vm.prank(inspector);
        escrow.approveStage(keccak256("r"));
        uint256 ends = escrow.stage(0).reviewEnds;
        vm.warp(ends);
        vm.prank(nino);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.ReviewClosed.selector, ends));
        escrow.object();
    }

    function test_Object_NewRoundResetsVotes() public {
        _sellAndBuild();
        vm.prank(inspector);
        escrow.approveStage(keccak256("fake"));
        vm.prank(giorgi);
        escrow.object();
        vm.prank(ana);
        escrow.object(); // rejected

        vm.prank(inspector);
        escrow.approveStage(keccak256("fixed")); // round 2
        assertEq(escrow.stage(0).objections, 0);
        vm.prank(giorgi);
        escrow.object(); // allowed again in the new round
        assertEq(escrow.stage(0).objections, P1);
    }

    // =========================================================================
    // 3. Failure → refunds ("think of the loser")
    // =========================================================================

    function test_Failure_AfterFoundation_BuyersGet80Percent() public {
        _sellAndBuild();
        _approveAndRelease(); // foundation 20% released
        vm.warp(escrow.stage(1).deadline + 1); // frame never approved
        escrow.markFailed();

        assertEq(uint8(escrow.state()), uint8(ApartmentEscrow.State.Failed));
        assertEq(escrow.refundPool(), (_total() * 8_000) / 10_000);

        vm.prank(nino);
        escrow.claimRefund();
        vm.prank(giorgi);
        escrow.claimRefund();
        vm.prank(ana);
        escrow.claimRefund();

        assertEq(gel.balanceOf(nino), (P0 * 8_000) / 10_000);
        assertEq(gel.balanceOf(giorgi), (P1 * 8_000) / 10_000);
        assertEq(gel.balanceOf(ana), (P2 * 8_000) / 10_000);

        // The developer still gets the foundation money that was earned.
        vm.prank(developer);
        escrow.withdraw();
        assertEq(gel.balanceOf(developer), (_total() * 2_000) / 10_000);
        assertEq(gel.balanceOf(address(escrow)), 0);
    }

    function test_MarkFailed_Reverts_BeforeDeadline() public {
        _sellAndBuild();
        vm.expectRevert(ApartmentEscrow.CannotFailYet.selector);
        escrow.markFailed();
    }

    function test_MarkFailed_Reverts_WhileUnderReview() public {
        _sellAndBuild();
        uint256 deadline = escrow.stage(0).deadline;
        vm.warp(deadline - 1);
        vm.prank(inspector);
        escrow.approveStage(keccak256("just in time"));
        vm.warp(deadline + 1); // deadline passed, but the approval came in time
        vm.expectRevert(ApartmentEscrow.CannotFailYet.selector);
        escrow.markFailed();
    }

    function test_ClaimRefund_Reverts_Twice() public {
        _sellAndBuild();
        vm.warp(escrow.stage(0).deadline + 1);
        escrow.markFailed();
        vm.startPrank(nino);
        escrow.claimRefund();
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.AlreadyRefunded.selector, nino));
        escrow.claimRefund();
        vm.stopPrank();
    }

    function test_ClaimRefund_Reverts_ForNonBuyer() public {
        _sellAndBuild();
        vm.warp(escrow.stage(0).deadline + 1);
        escrow.markFailed();
        vm.prank(luka);
        vm.expectRevert(abi.encodeWithSelector(ApartmentEscrow.NotABuyer.selector, luka));
        escrow.claimRefund();
    }

    function test_ClaimRefund_Reverts_WhileBuilding() public {
        _sellAndBuild();
        vm.prank(nino);
        vm.expectRevert(
            abi.encodeWithSelector(
                ApartmentEscrow.WrongState.selector, ApartmentEscrow.State.Failed, ApartmentEscrow.State.Building
            )
        );
        escrow.claimRefund();
    }

    /// @dev Lesson 6 mockCallRevert: if the token transfer fails, the whole refund
    ///      reverts and the buyer keeps their claim (nothing is marked refunded).
    function test_ClaimRefund_TokenFailure_KeepsClaim() public {
        _sellAndBuild();
        vm.warp(escrow.stage(0).deadline + 1);
        escrow.markFailed();

        vm.mockCallRevert(address(gel), abi.encodeWithSelector(IERC20.transfer.selector), "token down");
        vm.prank(nino);
        vm.expectRevert();
        escrow.claimRefund();
        assertFalse(escrow.refunded(nino));

        vm.clearMockedCalls();
        vm.prank(nino);
        escrow.claimRefund();
        assertEq(gel.balanceOf(nino), P0);
    }

    // =========================================================================
    // The demo story: a bribed inspector, then a developer who disappears
    // =========================================================================

    function test_DemoStory_BribedInspector_ThenDeveloperDisappears() public {
        _sellAndBuild();
        _approveAndRelease(); // 1. foundation honestly approved: 20% released

        vm.prank(inspector); // 2. bribed inspector approves a frame that isn't built
        escrow.approveStage(keccak256("FAKE frame photos"));
        vm.prank(giorgi);
        escrow.object();
        vm.prank(ana);
        escrow.object(); // 3. buyers block it
        assertEq(escrow.released(), (_total() * 2_000) / 10_000);

        vm.warp(escrow.stage(1).deadline + 1); // 4. developer disappears
        escrow.markFailed();
        vm.prank(nino);
        escrow.claimRefund();
        assertEq(gel.balanceOf(nino), (P0 * 8_000) / 10_000); // Nino gets 80% back
    }

    // =========================================================================
    // Fuzzing (Lesson 6 stretch)
    // =========================================================================

    /// @notice For ANY prices and ANY failure stage, refunds never exceed what is
    ///         locked, and every token is accounted for.
    function testFuzz_Refunds_AccountForEveryToken(uint96 a, uint96 b, uint96 c, uint8 stagesDone) public {
        a = uint96(bound(a, 1, type(uint96).max));
        b = uint96(bound(b, 1, type(uint96).max));
        c = uint96(bound(c, 1, type(uint96).max));
        stagesDone = uint8(bound(stagesDone, 0, 3));

        ApartmentEscrow.Config memory cfg = _config();
        cfg.prices = new uint256[](3);
        cfg.prices[0] = a;
        cfg.prices[1] = b;
        cfg.prices[2] = c;
        cfg.goal = 1;
        escrow = new ApartmentEscrow(cfg);
        nft.addProject(address(escrow));

        _sellAndBuild();
        for (uint256 i; i < stagesDone; ++i) {
            _approveAndRelease();
        }
        vm.warp(escrow.stage(stagesDone).deadline + 1);
        escrow.markFailed();

        vm.prank(nino);
        escrow.claimRefund();
        vm.prank(giorgi);
        escrow.claimRefund();
        vm.prank(ana);
        escrow.claimRefund();
        if (escrow.withdrawable() > 0) {
            vm.prank(developer);
            escrow.withdraw();
        }

        uint256 total = uint256(a) + b + c;
        assertLe(escrow.refundedTotal(), escrow.refundPool());
        assertLe(escrow.refundPool() - escrow.refundedTotal(), 3); // rounding dust only
        assertEq(gel.balanceOf(address(escrow)) + escrow.refundedTotal() + escrow.withdrawn(), total);
    }
}
