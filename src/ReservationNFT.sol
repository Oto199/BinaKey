// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ERC165Checker} from "@openzeppelin/contracts/utils/introspection/ERC165Checker.sol";
import {IApartmentEscrow} from "./IApartmentEscrow.sol";

/// @title ReservationNFT — BinaKey: proof that a buyer reserved a specific apartment
/// @notice One registry serves every building. Each apartment is one unique token.
/// @dev Built on the Lesson 8 BackerBadge pattern:
///      - token id = keccak256(project, unitId): deterministic, one per apartment
///      - an owner-managed allowlist of projects (`isProject`) keeps strangers out
///      - an ERC-165 check in `addProject` catches mistakes (it is not security:
///        "a contract grades its own homework")
///      - soulbound: reservations cannot be transferred (v1), so nobody can
///        claim twice by moving the token. Resale is on the roadmap.
contract ReservationNFT is ERC721, Ownable {
    error NotAProject(address caller);
    error NotAnApartmentEscrow(address account);
    error AlreadyReserved(uint256 id);
    error Soulbound(uint256 id);

    event ProjectAdded(address indexed project);

    mapping(address project => bool) public isProject;
    mapping(uint256 id => address project) public projectOf;
    mapping(uint256 id => uint256 unitId) public unitOf;

    constructor() ERC721("BinaKey Reservation", "BKEY") Ownable(msg.sender) {}

    /// @notice Allow `project` to mint reservations. Owner only.
    function addProject(address project) external onlyOwner {
        require(
            ERC165Checker.supportsInterface(project, type(IApartmentEscrow).interfaceId),
            NotAnApartmentEscrow(project)
        );
        isProject[project] = true;
        emit ProjectAdded(project);
    }

    /// @notice The token id of apartment `unitId` in building `project`.
    function tokenIdFor(address project, uint256 unitId) public pure returns (uint256) {
        return uint256(keccak256(abi.encode(project, unitId)));
    }

    /// @notice Mint the reservation for `unitId` to `to`. Registered projects only.
    /// @dev Uses `_mint`, not `_safeMint`: no callback into the receiver, so no
    ///      re-entrancy window here (Lesson 7).
    function mint(address to, uint256 unitId) external returns (uint256 id) {
        require(isProject[msg.sender], NotAProject(msg.sender));
        id = tokenIdFor(msg.sender, unitId);
        require(_ownerOf(id) == address(0), AlreadyReserved(id));
        projectOf[id] = msg.sender;
        unitOf[id] = unitId;
        _mint(to, id);
    }

    /// @dev Soulbound: allow mint (from == 0) and burn (to == 0), block transfers.
    function _update(address to, uint256 tokenId, address auth) internal override returns (address) {
        address from = _ownerOf(tokenId);
        require(from == address(0) || to == address(0), Soulbound(tokenId));
        return super._update(to, tokenId, auth);
    }
}
