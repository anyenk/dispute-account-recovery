// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./IArbitrator.sol";

/**
 * @title IArbitrable
 * @notice Interface for contracts that can be arbitrated
 * @dev Based on ERC-792 Arbitration Standard
 */
interface IArbitrable {
    /**
     * @notice Emitted when a ruling is given by the arbitrator
     * @param _arbitrator The arbitrator giving the ruling
     * @param _disputeID The ID of the dispute
     * @param _ruling The ruling given (0 = refuse to arbitrate)
     */
    event Ruling(
        IArbitrator indexed _arbitrator,
        uint256 indexed _disputeID,
        uint256 _ruling
    );

    /**
     * @notice Called by the arbitrator to give a ruling
     * @param _disputeID The ID of the dispute
     * @param _ruling The ruling (0 = refuse to arbitrate, 1 = claimant wins, 2 = defendant wins)
     */
    function rule(uint256 _disputeID, uint256 _ruling) external;
}
