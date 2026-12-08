// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {IERC4906} from "@openzeppelin/contracts/interfaces/IERC4906.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {Base64} from "@openzeppelin/contracts/utils/Base64.sol";
import {Strings} from "@openzeppelin/contracts/utils/Strings.sol";

/// @notice NFT whose holder edits its on-chain name, bio and colour, and can freeze it.
contract ProfileNFT is ERC721, IERC4906 {
    using Strings for uint256;

    struct Profile {
        string name;
        string bio;
        bytes3 color;
        bool frozen;
    }

    uint256 public constant MAX_NAME = 32; // bytes
    uint256 public constant MAX_BIO = 160; // bytes

    uint256 public nextId = 1;
    mapping(uint256 => Profile) public profiles;

    error NotHolder();
    error Frozen();
    error TooLong();

    constructor() ERC721("Editable Profile", "PROFILE") {}

    function mint(string calldata name_, string calldata bio, bytes3 color) external returns (uint256 id) {
        id = nextId++;
        _set(id, name_, bio, color);
        _mint(msg.sender, id);
    }

    function edit(uint256 id, string calldata name_, string calldata bio, bytes3 color) external {
        _checkEditable(id);
        _set(id, name_, bio, color);
        emit MetadataUpdate(id);
    }

    /// @notice Permanent, also for future holders.
    function freeze(uint256 id) external {
        _checkEditable(id);
        profiles[id].frozen = true;
        emit MetadataUpdate(id);
    }

    function tokenURI(uint256 id) public view override returns (string memory) {
        _requireOwned(id);
        Profile storage p = profiles[id];
        // Only the colour and id reach the SVG: holder text would need XML escaping.
        string memory svg = string.concat(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 400"><rect width="400" height="400" fill="#',
            _hex(p.color),
            '"/><text x="200" y="225" font-family="monospace" font-size="72" text-anchor="middle" fill="#fff" stroke="#000">#',
            id.toString(),
            "</text></svg>"
        );
        string memory json = string.concat(
            '{"name":"',
            Strings.escapeJSON(p.name),
            '","description":"',
            Strings.escapeJSON(p.bio),
            '","image":"data:image/svg+xml;base64,',
            Base64.encode(bytes(svg)),
            '","attributes":[{"trait_type":"Frozen","value":"',
            p.frozen ? "yes" : "no",
            '"}]}'
        );
        return string.concat("data:application/json;base64,", Base64.encode(bytes(json)));
    }

    function supportsInterface(bytes4 iid) public view override(ERC721, IERC165) returns (bool) {
        return iid == bytes4(0x49064906) || super.supportsInterface(iid); // ERC-4906
    }

    function _checkEditable(uint256 id) private view {
        // Approved operators (marketplaces) can move the token but not rewrite it.
        if (_requireOwned(id) != msg.sender) revert NotHolder();
        if (profiles[id].frozen) revert Frozen();
    }

    function _set(uint256 id, string calldata name_, string calldata bio, bytes3 color) private {
        if (bytes(name_).length > MAX_NAME || bytes(bio).length > MAX_BIO) revert TooLong();
        Profile storage p = profiles[id];
        p.name = name_;
        p.bio = bio;
        p.color = color;
    }

    function _hex(bytes3 c) private pure returns (string memory) {
        bytes memory digits = "0123456789abcdef";
        bytes memory out = new bytes(6);
        for (uint256 i; i < 3; ++i) {
            out[2 * i] = digits[uint8(c[i]) >> 4];
            out[2 * i + 1] = digits[uint8(c[i]) & 15];
        }
        return string(out);
    }
}
