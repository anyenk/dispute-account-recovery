// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IArbitrator
 * @notice Interface for Kleros-compatible arbitrators
 * @dev Based on ERC-792 Arbitration Standard
 */
interface IArbitrator {
    /**
     * @notice Emitted when a dispute is created
     * @param _disputeID The ID of the created dispute
     * @param _arbitrable The contract requesting arbitration
     */
    event DisputeCreation(uint256 indexed _disputeID, address indexed _arbitrable);

    /**
     * @notice Emitted when an appeal is possible
     * @param _disputeID The ID of the dispute
     * @param _arbitrable The contract that created the dispute
     */
    event AppealPossible(uint256 indexed _disputeID, address indexed _arbitrable);

    /**
     * @notice Emitted when a dispute receives a ruling
     * @param _disputeID The ID of the dispute
     * @param _ruling The ruling given by the arbitrator
     */
    event AppealDecision(uint256 indexed _disputeID, address indexed _arbitrable);

    /**
     * @notice Create a dispute with the specified number of choices
     * @param _choices Number of ruling options (excluding refuse to arbitrate)
     * @param _extraData Additional data for the arbitrator
     * @return disputeID The ID of the created dispute
     */
    function createDispute(
        uint256 _choices,
        bytes calldata _extraData
    ) external payable returns (uint256 disputeID);

    /**
     * @notice Get the cost of arbitration
     * @param _extraData Additional data for cost calculation (e.g., subcourt, juror count)
     * @return cost The arbitration cost in wei
     */
    function arbitrationCost(bytes calldata _extraData) external view returns (uint256 cost);

    /**
     * @notice Appeal a ruling
     * @param _disputeID The ID of the dispute to appeal
     * @param _extraData Additional data for the appeal
     */
    function appeal(uint256 _disputeID, bytes calldata _extraData) external payable;

    /**
     * @notice Get the cost of appeal
     * @param _disputeID The ID of the dispute
     * @param _extraData Additional data for cost calculation
     * @return cost The appeal cost in wei
     */
    function appealCost(
        uint256 _disputeID,
        bytes calldata _extraData
    ) external view returns (uint256 cost);

    /**
     * @notice Get the appeal period for a dispute
     * @param _disputeID The ID of the dispute
     * @return start The start of the appeal period
     * @return end The end of the appeal period
     */
    function appealPeriod(uint256 _disputeID) external view returns (uint256 start, uint256 end);

    /**
     * @notice Get the status of a dispute
     * @param _disputeID The ID of the dispute
     * @return status 0: Waiting, 1: Appealable, 2: Solved
     */
    function disputeStatus(uint256 _disputeID) external view returns (uint256 status);

    /**
     * @notice Get the current ruling of a dispute
     * @param _disputeID The ID of the dispute
     * @return ruling The current ruling
     */
    function currentRuling(uint256 _disputeID) external view returns (uint256 ruling);
}
