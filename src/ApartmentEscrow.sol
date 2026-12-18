// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ERC165} from "@openzeppelin/contracts/utils/introspection/ERC165.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IApartmentEscrow} from "./IApartmentEscrow.sol";
import {ReservationNFT} from "./ReservationNFT.sol";

/// @title ApartmentEscrow — ბინა ნდობით (Bina Trust)
/// @notice A milestone escrow for ONE off-plan building.
///         Buyers pay into this contract, not to the developer. Money is released
///         stage by stage (foundation, frame, roof, keys) only when:
///           1. the independent inspector approves the stage (with a report hash), and
///           2. buyers holding at least half of the deposits do NOT object in time.
///         If a stage deadline passes, anyone can mark the project failed and every
///         buyer takes back their share of the money that is still locked.
/// @dev UNAUDITED. Testnet only. No proxy: the rules cannot change after buyers pay
///      (Lesson 11: "immutable + well tested" is the default).
///      Course map (see README): L5 state machine, errors, events, modifiers;
///      L7 checks-effects-interactions + nonReentrant + pull-over-push;
///      L8 ERC-20 approve + safeTransferFrom, ERC-721, ERC-165; L12 struct packing.
contract ApartmentEscrow is IApartmentEscrow, ERC165, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // --- Types ---------------------------------------------------------------

    /// @notice Lesson 5 (YouTube hackathon angle): an explicit lifecycle.
    enum State {
        Selling, // apartments can be reserved
        Building, // stages are approved and released one by one
        Completed, // every stage released: the developer was paid in full
        Failed // a deadline was missed: buyers claim refunds
    }

    enum StageStatus {
        Pending, // waiting for the inspector
        UnderReview, // inspector approved, buyers may object until `reviewEnds`
        Released // money for this stage went to the developer
    }

    /// @dev Lesson 12: the first five fields pack into ONE storage slot
    ///      (16 + 64 + 64 + 32 + 8 = 184 bits), so reading/writing them together
    ///      costs one SLOAD/SSTORE instead of five.
    struct Stage {
        uint16 bps; // share of the total, in basis points (10_000 = 100%)
        uint64 deadline; // the inspector must approve before this
        uint64 reviewEnds; // end of the objection window
        uint32 round; // bumps on every approval, so old objections don't count
        StageStatus status;
        bytes32 reportHash; // Lesson 1: keccak256 of the off-chain inspection report
        uint256 objections; // deposit-weighted objections in the current round
    }

    /// @notice Everything the constructor needs, as one struct (avoids "stack too deep").
    struct Config {
        IERC20 token;
        ReservationNFT nft;
        address developer;
        address inspector;
        uint256 goal; // minimum total deposits to start building
        uint256 salesDeadline;
        uint256 reviewPeriod; // objection window length, in seconds
        uint256[] prices; // price of each apartment, in token units
        uint16[] stageBps; // must add up to 10_000
        uint64[] stageDeadlines; // strictly increasing, after salesDeadline
    }

    uint256 internal constant BPS = 10_000;

    // --- State ---------------------------------------------------------------

    IERC20 public immutable token;
    ReservationNFT public immutable nft;
    address public immutable developer;
    address public immutable inspector;
    uint256 public immutable goal;
    uint256 public immutable salesDeadline;
    uint256 public immutable reviewPeriod;

    State public state;
    uint256 public currentStage;
    uint256 public unitsSold;
    uint256 public totalDeposits;
    /// @notice Total released to the developer across all stages.
    uint256 public released;
    /// @notice Part of `released` the developer already pulled out.
    uint256 public withdrawn;
    /// @notice Money still locked at the moment of failure, shared among buyers.
    uint256 public refundPool;
    uint256 public refundedTotal;

    uint256[] internal _prices;
    Stage[] internal _stages;

    mapping(uint256 unitId => address buyer) public buyerOf;
    mapping(address buyer => uint256 amount) public deposits;
    mapping(address buyer => bool) public refunded;
    mapping(uint256 stage => mapping(uint32 round => mapping(address buyer => bool))) public hasObjected;

    // --- Errors (Lesson 5: cheaper than strings, and carry data) -------------

    error ZeroAddress();
    error SameParty();
    error NoUnits();
    error ZeroPrice(uint256 unitId);
    error BadGoal(uint256 goal, uint256 maxPossible);
    error BadStages();
    error BadDeadlines();
    error ZeroReviewPeriod();
    error StagesMustSum(uint256 total);
    error WrongState(State expected, State actual);
    error SalesClosed();
    error SalesStillOpen();
    error UnknownUnit(uint256 unitId);
    error UnitTaken(uint256 unitId, address buyer);
    error PartyCannotBuy(address party);
    error NotInspector(address sender);
    error NotDeveloper(address sender);
    error NotABuyer(address sender);
    error EmptyReport();
    error StageNotPending(uint256 stage);
    error StageNotUnderReview(uint256 stage);
    error StageDeadlinePassed(uint256 stage, uint256 deadline);
    error ReviewOpen(uint256 endsAt);
    error ReviewClosed(uint256 endedAt);
    error AlreadyObjected(address buyer);
    error CannotFailYet();
    error AlreadyRefunded(address buyer);
    error NothingToWithdraw();

    // --- Events (Lesson 5/10: `indexed` so the front-end can filter) ---------

    event Reserved(address indexed buyer, uint256 indexed unitId, uint256 price, uint256 tokenId);
    event BuildingStarted(uint256 totalDeposits);
    event StageApproved(uint256 indexed stage, uint32 round, bytes32 reportHash, uint256 reviewEnds);
    event Objected(address indexed buyer, uint256 indexed stage, uint256 weight, uint256 totalObjections);
    event StageRejected(uint256 indexed stage, uint32 round, uint256 objections);
    event StageReleased(uint256 indexed stage, uint256 amount);
    event ProjectCompleted(uint256 totalReleased);
    event Withdrawn(address indexed developer, uint256 amount);
    event ProjectFailed(uint256 indexed stage, uint256 refundPool);
    event Refunded(address indexed buyer, uint256 amount);

    // --- Modifiers -----------------------------------------------------------

    modifier onlyInspector() {
        require(msg.sender == inspector, NotInspector(msg.sender));
        _;
    }

    modifier onlyDeveloper() {
        require(msg.sender == developer, NotDeveloper(msg.sender));
        _;
    }

    modifier inState(State expected) {
        require(state == expected, WrongState(expected, state));
        _;
    }

    // --- Constructor ---------------------------------------------------------

    /// @dev Lesson 6 asked: "what if goal == 0?" Every bad config reverts here.
    constructor(Config memory c) {
        require(
            address(c.token) != address(0) && address(c.nft) != address(0) && c.developer != address(0)
                && c.inspector != address(0),
            ZeroAddress()
        );
        require(c.developer != c.inspector, SameParty());
        require(c.prices.length > 0, NoUnits());
        require(c.salesDeadline > block.timestamp, BadDeadlines());
        require(c.reviewPeriod > 0, ZeroReviewPeriod());
        require(c.stageBps.length > 0 && c.stageBps.length == c.stageDeadlines.length, BadStages());

        uint256 priceSum;
        for (uint256 i; i < c.prices.length; ++i) {
            require(c.prices[i] > 0, ZeroPrice(i));
            priceSum += c.prices[i];
            _prices.push(c.prices[i]);
        }
        require(c.goal > 0 && c.goal <= priceSum, BadGoal(c.goal, priceSum));

        uint256 bpsSum;
        uint256 previous = c.salesDeadline;
        for (uint256 i; i < c.stageBps.length; ++i) {
            require(c.stageBps[i] > 0, BadStages());
            require(c.stageDeadlines[i] > previous, BadDeadlines());
            previous = c.stageDeadlines[i];
            bpsSum += c.stageBps[i];
            _stages.push(
                Stage({
                    bps: c.stageBps[i],
                    deadline: c.stageDeadlines[i],
                    reviewEnds: 0,
                    round: 0,
                    status: StageStatus.Pending,
                    reportHash: bytes32(0),
                    objections: 0
                })
            );
        }
        require(bpsSum == BPS, StagesMustSum(bpsSum));

        token = c.token;
        nft = c.nft;
        developer = c.developer;
        inspector = c.inspector;
        goal = c.goal;
        salesDeadline = c.salesDeadline;
        reviewPeriod = c.reviewPeriod;
    }

    // --- 1. Selling ----------------------------------------------------------

    /// @notice Reserve apartment `unitId`. Approve the token for its price first.
    /// @dev Lesson 8, step 3: approve + safeTransferFrom (not the front-runnable
    ///      balance-difference trick). Lesson 7: effects before interactions.
    function reserve(uint256 unitId) external inState(State.Selling) nonReentrant {
        require(block.timestamp <= salesDeadline, SalesClosed());
        require(unitId < _prices.length, UnknownUnit(unitId));
        require(buyerOf[unitId] == address(0), UnitTaken(unitId, buyerOf[unitId]));
        // The developer and inspector must not vote on their own work.
        // (Lesson 1/8 Sybil caveat: they could still use other addresses. See README.)
        require(msg.sender != developer && msg.sender != inspector, PartyCannotBuy(msg.sender));

        uint256 price = _prices[unitId];
        // Effects
        buyerOf[unitId] = msg.sender;
        deposits[msg.sender] += price;
        totalDeposits += price;
        unitsSold += 1;
        // Interactions
        token.safeTransferFrom(msg.sender, address(this), price);
        uint256 tokenId = nft.mint(msg.sender, unitId);
        emit Reserved(msg.sender, unitId, price, tokenId);
    }

    /// @notice End the sale. Anyone may call it once the sales deadline passed
    ///         or every apartment is sold ("good samaritan" pattern, Lesson 5).
    ///         Goal met: building starts. Goal missed: the project fails and
    ///         every buyer gets 100% back.
    function closeSales() external inState(State.Selling) {
        require(block.timestamp > salesDeadline || unitsSold == _prices.length, SalesStillOpen());
        if (totalDeposits >= goal) {
            state = State.Building;
            emit BuildingStarted(totalDeposits);
        } else {
            _fail();
        }
    }

    // --- 2. Building ---------------------------------------------------------

    /// @notice The inspector approves the current stage and opens the objection window.
    /// @param reportHash keccak256 of the inspection report (photos/PDF kept off-chain).
    /// @dev Lesson 11: the inspector IS an oracle, i.e. untrusted input.
    ///      That is why buyers get a veto below.
    function approveStage(bytes32 reportHash) external onlyInspector inState(State.Building) {
        require(reportHash != bytes32(0), EmptyReport());
        uint256 i = currentStage;
        Stage storage s = _stages[i];
        require(s.status == StageStatus.Pending, StageNotPending(i));
        require(block.timestamp <= s.deadline, StageDeadlinePassed(i, s.deadline));

        s.status = StageStatus.UnderReview;
        s.round += 1;
        s.reportHash = reportHash;
        s.objections = 0;
        s.reviewEnds = uint64(block.timestamp + reviewPeriod);
        emit StageApproved(i, s.round, reportHash, s.reviewEnds);
    }

    /// @notice A buyer objects to the current approval ("the frame is NOT built").
    ///         Votes are weighted by money deposited, not by address count:
    ///         1,000 empty wallets have zero weight (Sybil resistance, Lesson 1/8).
    ///         Once objections reach half of all deposits, the approval is rejected.
    function object() external inState(State.Building) {
        uint256 weight = deposits[msg.sender];
        require(weight > 0, NotABuyer(msg.sender));
        uint256 i = currentStage;
        Stage storage s = _stages[i];
        require(s.status == StageStatus.UnderReview, StageNotUnderReview(i));
        require(block.timestamp < s.reviewEnds, ReviewClosed(s.reviewEnds));
        require(!hasObjected[i][s.round][msg.sender], AlreadyObjected(msg.sender));

        hasObjected[i][s.round][msg.sender] = true;
        s.objections += weight;
        emit Objected(msg.sender, i, weight, s.objections);

        if (s.objections * 2 >= totalDeposits) {
            s.status = StageStatus.Pending; // back to the inspector
            emit StageRejected(i, s.round, s.objections);
        }
    }

    /// @notice Release the current stage once its objection window closed without
    ///         a majority objecting. Anyone may call it (a keeper bot, a buyer, the developer).
    function releaseStage() external inState(State.Building) {
        uint256 i = currentStage;
        Stage storage s = _stages[i];
        require(s.status == StageStatus.UnderReview, StageNotUnderReview(i));
        require(block.timestamp >= s.reviewEnds, ReviewOpen(s.reviewEnds));

        bool last = i == _stages.length - 1;
        // The last stage takes the remainder, so rounding dust never stays locked.
        uint256 amount = last ? totalDeposits - released : (totalDeposits * s.bps) / BPS;
        s.status = StageStatus.Released;
        released += amount;
        emit StageReleased(i, amount);

        if (last) {
            state = State.Completed;
            emit ProjectCompleted(released);
        } else {
            currentStage = i + 1;
        }
    }

    /// @notice The developer pulls released money (Lesson 7: pull over push).
    function withdraw() external onlyDeveloper nonReentrant {
        uint256 amount = released - withdrawn;
        require(amount > 0, NothingToWithdraw());
        withdrawn = released; // Effects
        token.safeTransfer(developer, amount); // Interactions
        emit Withdrawn(developer, amount);
    }

    // --- 3. Failure ----------------------------------------------------------

    /// @notice If the current stage was not approved before its deadline, anyone
    ///         can mark the project failed. Nobody, not even the developer, can stop it.
    /// @dev "Think of the loser" (Lesson 11): a buyer loses at most the stages
    ///      already released, never the money still locked.
    function markFailed() external inState(State.Building) {
        Stage storage s = _stages[currentStage];
        require(s.status == StageStatus.Pending && block.timestamp > s.deadline, CannotFailYet());
        _fail();
    }

    /// @notice Each buyer pulls their own refund: deposit × locked ÷ total deposits.
    /// @dev No loop over buyers: one reverting buyer can't block everyone (Lesson 7, DoS).
    ///      Checks-effects-interactions AND nonReentrant: either alone stops re-entrancy.
    function claimRefund() external inState(State.Failed) nonReentrant {
        uint256 deposit = deposits[msg.sender];
        require(deposit > 0, NotABuyer(msg.sender));
        require(!refunded[msg.sender], AlreadyRefunded(msg.sender));

        uint256 amount = (deposit * refundPool) / totalDeposits;
        refunded[msg.sender] = true; // Effects
        refundedTotal += amount;
        token.safeTransfer(msg.sender, amount); // Interactions
        emit Refunded(msg.sender, amount);
    }

    function _fail() internal {
        state = State.Failed;
        refundPool = totalDeposits - released;
        emit ProjectFailed(currentStage, refundPool);
    }

    // --- Views ---------------------------------------------------------------

    function unitCount() external view returns (uint256) {
        return _prices.length;
    }

    function priceOf(uint256 unitId) external view returns (uint256) {
        return _prices[unitId];
    }

    function stageCount() external view returns (uint256) {
        return _stages.length;
    }

    function stage(uint256 i) external view returns (Stage memory) {
        return _stages[i];
    }

    /// @notice What the developer can withdraw right now.
    function withdrawable() external view returns (uint256) {
        return released - withdrawn;
    }

    /// @notice What `buyer` would get from `claimRefund` (0 unless Failed).
    function refundOf(address buyer) external view returns (uint256) {
        if (state != State.Failed || refunded[buyer] || totalDeposits == 0) return 0;
        return (deposits[buyer] * refundPool) / totalDeposits;
    }

    /// @notice Lesson 8, ERC-165: announce that we implement IApartmentEscrow.
    function supportsInterface(bytes4 interfaceId) public view override returns (bool) {
        return interfaceId == type(IApartmentEscrow).interfaceId || super.supportsInterface(interfaceId);
    }
}
