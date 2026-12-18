// SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ApartmentEscrow} from "../src/ApartmentEscrow.sol";
import {ReservationNFT} from "../src/ReservationNFT.sol";
import {TestGEL} from "../src/TestGEL.sol";

/// @title DeployBinaTrust — repeatable deployment (Lesson 9 pattern)
/// @notice Deploys TestGEL (unless TOKEN is set), the ReservationNFT registry (unless
///         NFT is set), one ApartmentEscrow building, and registers it with the NFT.
///         The broadcasting account becomes the developer.
/// @dev Config lookup: NAME_<chainid>, then NAME, then the default (same `_config`
///      helper as the course's DeployEscrow). Times are in MINUTES so a demo can run
///      on Sepolia in real time.
///
///      Local dry run:
///        anvil
///        INSPECTOR=0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
///          forge script script/DeployBinaTrust.s.sol --rpc-url http://127.0.0.1:8545
///
///      Sepolia, deploy + verify (keystore account, no raw private key):
///        forge script script/DeployBinaTrust.s.sol \
///          --rpc-url $SEPOLIA_RPC_URL --account deployer --broadcast \
///          --verify --etherscan-api-key $ETHERSCAN_API_KEY
contract DeployBinaTrust is Script {
    function run() external returns (IERC20 token, ReservationNFT nft, ApartmentEscrow escrow) {
        address inspector = vm.envAddress("INSPECTOR");
        uint256 salesMinutes = _config("SALES_MINUTES", 7 days / 60);
        uint256 reviewMinutes = _config("REVIEW_MINUTES", 3 days / 60);
        uint256 stageMinutes = _config("STAGE_MINUTES", 30 days / 60);
        address existingToken = vm.envOr("TOKEN", address(0));
        address existingNft = vm.envOr("NFT", address(0));

        ApartmentEscrow.Config memory c;
        c.inspector = inspector;
        c.salesDeadline = block.timestamp + salesMinutes * 1 minutes;
        c.reviewPeriod = reviewMinutes * 1 minutes;
        // Four apartments, priced in test lari (18 decimals).
        c.prices = new uint256[](4);
        c.prices[0] = 120_000 ether;
        c.prices[1] = 130_000 ether;
        c.prices[2] = 150_000 ether;
        c.prices[3] = 100_000 ether;
        c.goal = _config("GOAL_GEL", 300_000) * 1 ether;
        // Foundation 20%, frame 30%, roof & facade 30%, keys 20%.
        c.stageBps = new uint16[](4);
        c.stageBps[0] = 2_000;
        c.stageBps[1] = 3_000;
        c.stageBps[2] = 3_000;
        c.stageBps[3] = 2_000;
        c.stageDeadlines = new uint64[](4);
        for (uint256 i; i < 4; ++i) {
            c.stageDeadlines[i] = uint64(c.salesDeadline + (i + 1) * stageMinutes * 1 minutes);
        }

        vm.startBroadcast();
        c.developer = vm.envOr("DEVELOPER", msg.sender);
        token = existingToken == address(0) ? IERC20(address(new TestGEL())) : IERC20(existingToken);
        nft = existingNft == address(0) ? new ReservationNFT() : ReservationNFT(existingNft);
        c.token = token;
        c.nft = nft;
        escrow = new ApartmentEscrow(c);
        nft.addProject(address(escrow)); // the broadcaster must own the NFT registry
        vm.stopBroadcast();

        console2.log("TestGEL token:   ", address(token));
        console2.log("ReservationNFT:  ", address(nft));
        console2.log("ApartmentEscrow: ", address(escrow));
        console2.log("Developer:       ", c.developer);
        console2.log("Inspector:       ", inspector);
        console2.log("Sales deadline:  ", c.salesDeadline);
    }

    /// @dev Looks up `NAME_<chainid>`, then `NAME`, then the default (Lesson 9).
    function _config(string memory name, uint256 defaultValue) internal view returns (uint256) {
        uint256 generic = vm.envOr(name, defaultValue);
        string memory key = string.concat(name, "_", vm.toString(block.chainid));
        return vm.envOr(key, generic);
    }
}
