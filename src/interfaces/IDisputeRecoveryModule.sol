// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IDisputeRecoveryModule
 * @notice Interface for smart account recovery via decentralized dispute resolution
 * @dev Designed for ERC-4337 smart accounts using Kleros-compatible arbitrators
 */
interface IDisputeRecoveryModule {
    /// @notice Recovery request status
    enum RecoveryStatus {
        None,           // No recovery initiated
        Pending,        // Dispute created, awaiting ruling
        Approved,       // Ruling favors claimant, ready to execute
        Executed,       // Recovery completed
        Rejected,       // Ruling favors defendant (current owner)
        Cancelled       // Cancelled by current owner
    }

    /// @notice Recovery request data
    struct RecoveryRequest {
        address account;        // Smart account to recover
        address claimant;       // Address requesting recovery
        address newOwner;       // Proposed new owner
        bytes32 evidenceHash;   // IPFS hash of evidence bundle
        uint256 disputeId;      // Arbitrator dispute ID
        uint256 createdAt;      // Timestamp of request creation
        RecoveryStatus status;  // Current status
    }

    /// @notice Emitted when a recovery is initiated
    event RecoveryInitiated(
        uint256 indexed requestId,
        uint256 indexed disputeId,
        address indexed account,
        address claimant,
        address newOwner,
        bytes32 evidenceHash
    );

    /// @notice Emitted when a recovery is executed
    event RecoveryExecuted(
        uint256 indexed requestId,
        address indexed account,
        address indexed newOwner
    );

    /// @notice Emitted when a recovery is cancelled
    event RecoveryCancelled(uint256 indexed requestId, address indexed account);

    /// @notice Emitted when evidence is submitted
    event EvidenceSubmitted(
        uint256 indexed requestId,
        address indexed submitter,
        string evidenceURI
    );

    /**
     * @notice Initiate account recovery via dispute
     * @param account The smart account to recover
     * @param newOwner Proposed new owner address
     * @param evidenceHash IPFS hash of recovery evidence
     * @return requestId The recovery request ID
     * @return disputeId The arbitrator dispute ID
     */
    function initiateRecovery(
        address account,
        address newOwner,
        bytes32 evidenceHash
    ) external payable returns (uint256 requestId, uint256 disputeId);

    /**
     * @notice Execute recovery after successful ruling
     * @param requestId The recovery request ID
     */
    function executeRecovery(uint256 requestId) external;

    /**
     * @notice Cancel recovery if owner regains access
     * @dev Only callable by current account owner
     * @param requestId The recovery request ID
     */
    function cancelRecovery(uint256 requestId) external;

    /**
     * @notice Submit additional evidence for a recovery request
     * @param requestId The recovery request ID
     * @param evidenceURI URI pointing to evidence (e.g., IPFS)
     */
    function submitEvidence(uint256 requestId, string calldata evidenceURI) external;

    /**
     * @notice Get recovery request details
     * @param requestId The recovery request ID
     * @return request The recovery request data
     */
    function getRecoveryRequest(
        uint256 requestId
    ) external view returns (RecoveryRequest memory request);

    /**
     * @notice Get arbitration cost for initiating recovery
     * @return cost The required payment in wei
     */
    function getArbitrationCost() external view returns (uint256 cost);

    /**
     * @notice Check if a recovery can be executed
     * @param requestId The recovery request ID
     * @return canExecute True if recovery can be executed
     */
    function canExecuteRecovery(uint256 requestId) external view returns (bool canExecute);
}
