// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../src/interfaces/IArbitrator.sol";
import "../src/interfaces/IArbitrable.sol";

/**
 * @title MockArbitrator
 * @notice Mock arbitrator for testing dispute resolution
 */
contract MockArbitrator is IArbitrator {
    uint256 public constant ARBITRATION_COST = 0.1 ether;
    uint256 public disputeCount;

    mapping(uint256 => address) public disputeArbitrable;
    mapping(uint256 => uint256) public disputeRuling;
    mapping(uint256 => uint256) public disputeStatusValue;

    function createDispute(
        uint256 /* _choices */,
        bytes calldata /* _extraData */
    ) external payable override returns (uint256 disputeID) {
        require(msg.value >= ARBITRATION_COST, "Insufficient fee");

        disputeID = ++disputeCount;
        disputeArbitrable[disputeID] = msg.sender;
        disputeStatusValue[disputeID] = 0; // Waiting

        emit DisputeCreation(disputeID, msg.sender);
    }

    function arbitrationCost(
        bytes calldata /* _extraData */
    ) external pure override returns (uint256) {
        return ARBITRATION_COST;
    }

    /// @notice Test helper: give a ruling
    function giveRuling(uint256 _disputeID, uint256 _ruling) external {
        require(disputeArbitrable[_disputeID] != address(0), "Dispute doesn't exist");

        disputeRuling[_disputeID] = _ruling;
        disputeStatusValue[_disputeID] = 2; // Solved

        IArbitrable(disputeArbitrable[_disputeID]).rule(_disputeID, _ruling);
    }

    function appeal(uint256 /* _disputeID */, bytes calldata /* _extraData */) external payable override {
        // Not implemented for mock
    }

    function appealCost(
        uint256 /* _disputeID */,
        bytes calldata /* _extraData */
    ) external pure override returns (uint256) {
        return ARBITRATION_COST * 2;
    }

    function appealPeriod(
        uint256 /* _disputeID */
    ) external pure override returns (uint256 start, uint256 end) {
        return (0, 0);
    }

    function disputeStatus(uint256 _disputeID) external view override returns (uint256) {
        return disputeStatusValue[_disputeID];
    }

    function currentRuling(uint256 _disputeID) external view override returns (uint256) {
        return disputeRuling[_disputeID];
    }
}

/**
 * @title MockSmartAccount
 * @notice Mock ERC-4337 style smart account for testing
 */
contract MockSmartAccount {
    address public owner;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    constructor(address _owner) {
        owner = _owner;
    }

    function transferOwnership(address newOwner) external {
        // In real implementation, this would check the caller is authorized
        // For testing, we allow the recovery module to call this
        address previousOwner = owner;
        owner = newOwner;
        emit OwnershipTransferred(previousOwner, newOwner);
    }
}
