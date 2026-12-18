// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title IApartmentEscrow — what ReservationNFT expects from a project
/// @dev Lesson 8: `type(IApartmentEscrow).interfaceId` is the ERC-165 id every
///      project announces. The NFT checks it in `addProject`.
interface IApartmentEscrow {
    function reserve(uint256 unitId) external;
    function buyerOf(uint256 unitId) external view returns (address);
}
