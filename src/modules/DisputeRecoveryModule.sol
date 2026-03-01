// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../interfaces/IArbitrator.sol";
import "../interfaces/IArbitrable.sol";
import "../interfaces/IDisputeRecoveryModule.sol";

/**
 * @title DisputeRecoveryModule
 * @notice Smart account recovery module using decentralized dispute resolution
 * @dev Implements ERC-792 IArbitrable for Kleros integration
 * 
 * Recovery Flow:
 * 1. Claimant calls initiateRecovery() with evidence and arbitration fee
 * 2. Dispute is created with the arbitrator (e.g., Kleros)
 * 3. Jurors review evidence and vote
 * 4. If ruling favors claimant, anyone can call executeRecovery()
 * 5. Smart account ownership is transferred to newOwner
 * 
 * Security:
 * - Current owner can cancel during dispute period
 * - Execution delay allows legitimate owners to react
 * - Economic incentives align jurors with truthful rulings
 */
contract DisputeRecoveryModule is IDisputeRecoveryModule, IArbitrable {
    // ============ Constants ============

    /// @notice Number of ruling options (1 = claimant wins, 2 = defendant wins)
    uint256 public constant NUM_RULING_OPTIONS = 2;

    /// @notice Ruling: refuse to arbitrate (default, no action taken)
    uint256 public constant RULING_REFUSE = 0;

    /// @notice Ruling: claimant wins, recovery approved
    uint256 public constant RULING_CLAIMANT_WINS = 1;

    /// @notice Ruling: defendant wins, recovery rejected
    uint256 public constant RULING_DEFENDANT_WINS = 2;

    /// @notice Execution delay after ruling (allows owner to appeal)
    uint256 public constant EXECUTION_DELAY = 1 days;

    // ============ State Variables ============

    /// @notice The arbitrator contract (e.g., Kleros)
    IArbitrator public immutable arbitrator;

    /// @notice Extra data for arbitrator (subcourt, juror count, etc.)
    bytes public arbitratorExtraData;

    /// @notice Recovery request counter
    uint256 public requestCount;

    /// @notice Recovery requests by ID
    mapping(uint256 => RecoveryRequest) public recoveryRequests;

    /// @notice Mapping from dispute ID to request ID
    mapping(uint256 => uint256) public disputeToRequest;

    /// @notice Ruling timestamps (for execution delay)
    mapping(uint256 => uint256) public rulingTimestamp;

    /// @notice Evidence group ID for each request (for ERC-1497)
    mapping(uint256 => uint256) public evidenceGroupID;

    // ============ Errors ============

    error InsufficientArbitrationFee();
    error InvalidAccount();
    error InvalidNewOwner();
    error RecoveryNotPending();
    error RecoveryNotApproved();
    error ExecutionDelayNotPassed();
    error OnlyArbitrator();
    error OnlyAccountOwner();
    error RecoveryAlreadyExists();

    // ============ Constructor ============

    /**
     * @notice Deploy the recovery module
     * @param _arbitrator Address of the Kleros arbitrator
     * @param _arbitratorExtraData Extra data for dispute creation (subcourt, jurors)
     */
    constructor(address _arbitrator, bytes memory _arbitratorExtraData) {
        arbitrator = IArbitrator(_arbitrator);
        arbitratorExtraData = _arbitratorExtraData;
    }

    // ============ External Functions ============

    /**
     * @inheritdoc IDisputeRecoveryModule
     */
    function initiateRecovery(
        address account,
        address newOwner,
        bytes32 evidenceHash
    ) external payable returns (uint256 requestId, uint256 disputeId) {
        if (account == address(0)) revert InvalidAccount();
        if (newOwner == address(0)) revert InvalidNewOwner();

        uint256 arbitrationCost = arbitrator.arbitrationCost(arbitratorExtraData);
        if (msg.value < arbitrationCost) revert InsufficientArbitrationFee();

        // Create dispute with arbitrator
        disputeId = arbitrator.createDispute{value: arbitrationCost}(
            NUM_RULING_OPTIONS,
            arbitratorExtraData
        );

        // Create recovery request
        requestId = ++requestCount;
        recoveryRequests[requestId] = RecoveryRequest({
            account: account,
            claimant: msg.sender,
            newOwner: newOwner,
            evidenceHash: evidenceHash,
            disputeId: disputeId,
            createdAt: block.timestamp,
            status: RecoveryStatus.Pending
        });

        disputeToRequest[disputeId] = requestId;
        evidenceGroupID[requestId] = requestId; // Use request ID as evidence group

        emit RecoveryInitiated(
            requestId,
            disputeId,
            account,
            msg.sender,
            newOwner,
            evidenceHash
        );

        // Refund excess payment
        if (msg.value > arbitrationCost) {
            (bool success, ) = msg.sender.call{value: msg.value - arbitrationCost}("");
            require(success, "Refund failed");
        }
    }

    /**
     * @inheritdoc IDisputeRecoveryModule
     */
    function executeRecovery(uint256 requestId) external {
        RecoveryRequest storage request = recoveryRequests[requestId];

        if (request.status != RecoveryStatus.Approved) revert RecoveryNotApproved();

        uint256 ruledAt = rulingTimestamp[requestId];
        if (block.timestamp < ruledAt + EXECUTION_DELAY) {
            revert ExecutionDelayNotPassed();
        }

        request.status = RecoveryStatus.Executed;

        // Execute ownership transfer on the smart account
        _transferOwnership(request.account, request.newOwner);

        emit RecoveryExecuted(requestId, request.account, request.newOwner);
    }

    /**
     * @inheritdoc IDisputeRecoveryModule
     */
    function cancelRecovery(uint256 requestId) external {
        RecoveryRequest storage request = recoveryRequests[requestId];

        if (request.status != RecoveryStatus.Pending && 
            request.status != RecoveryStatus.Approved) {
            revert RecoveryNotPending();
        }

        // Verify caller is the current owner of the account
        if (!_isAccountOwner(request.account, msg.sender)) {
            revert OnlyAccountOwner();
        }

        request.status = RecoveryStatus.Cancelled;

        emit RecoveryCancelled(requestId, request.account);
    }

    /**
     * @inheritdoc IDisputeRecoveryModule
     */
    function submitEvidence(uint256 requestId, string calldata evidenceURI) external {
        RecoveryRequest storage request = recoveryRequests[requestId];

        if (request.status != RecoveryStatus.Pending) revert RecoveryNotPending();

        emit EvidenceSubmitted(requestId, msg.sender, evidenceURI);
    }

    /**
     * @inheritdoc IArbitrable
     */
    function rule(uint256 _disputeID, uint256 _ruling) external override {
        if (msg.sender != address(arbitrator)) revert OnlyArbitrator();

        uint256 requestId = disputeToRequest[_disputeID];
        RecoveryRequest storage request = recoveryRequests[requestId];

        if (request.status != RecoveryStatus.Pending) revert RecoveryNotPending();

        rulingTimestamp[requestId] = block.timestamp;

        if (_ruling == RULING_CLAIMANT_WINS) {
            request.status = RecoveryStatus.Approved;
        } else {
            // RULING_REFUSE or RULING_DEFENDANT_WINS
            request.status = RecoveryStatus.Rejected;
        }

        emit Ruling(arbitrator, _disputeID, _ruling);
    }

    // ============ View Functions ============

    /**
     * @inheritdoc IDisputeRecoveryModule
     */
    function getRecoveryRequest(
        uint256 requestId
    ) external view returns (RecoveryRequest memory) {
        return recoveryRequests[requestId];
    }

    /**
     * @inheritdoc IDisputeRecoveryModule
     */
    function getArbitrationCost() external view returns (uint256) {
        return arbitrator.arbitrationCost(arbitratorExtraData);
    }

    /**
     * @inheritdoc IDisputeRecoveryModule
     */
    function canExecuteRecovery(uint256 requestId) external view returns (bool) {
        RecoveryRequest storage request = recoveryRequests[requestId];

        if (request.status != RecoveryStatus.Approved) return false;

        uint256 ruledAt = rulingTimestamp[requestId];
        return block.timestamp >= ruledAt + EXECUTION_DELAY;
    }

    /**
     * @notice Get remaining time until recovery can be executed
     * @param requestId The recovery request ID
     * @return remainingTime Seconds until execution is possible (0 if ready)
     */
    function getRemainingExecutionDelay(
        uint256 requestId
    ) external view returns (uint256 remainingTime) {
        RecoveryRequest storage request = recoveryRequests[requestId];

        if (request.status != RecoveryStatus.Approved) return type(uint256).max;

        uint256 ruledAt = rulingTimestamp[requestId];
        uint256 executeAt = ruledAt + EXECUTION_DELAY;

        if (block.timestamp >= executeAt) return 0;
        return executeAt - block.timestamp;
    }

    // ============ Internal Functions ============

    /**
     * @notice Transfer ownership of the smart account
     * @dev Override this for specific account implementations (Safe, ERC-4337, etc.)
     * @param account The smart account address
     * @param newOwner The new owner address
     */
    function _transferOwnership(address account, address newOwner) internal virtual {
        // Default implementation for ERC-4337 accounts
        // This should be overridden for specific account types
        
        // Example: Call the account's transferOwnership function
        (bool success, ) = account.call(
            abi.encodeWithSignature("transferOwnership(address)", newOwner)
        );
        require(success, "Ownership transfer failed");
    }

    /**
     * @notice Check if an address is the current owner of an account
     * @dev Override this for specific account implementations
     * @param account The smart account address
     * @param potentialOwner The address to check
     * @return isOwner True if potentialOwner owns the account
     */
    function _isAccountOwner(
        address account,
        address potentialOwner
    ) internal view virtual returns (bool isOwner) {
        // Default implementation: call owner() on the account
        (bool success, bytes memory data) = account.staticcall(
            abi.encodeWithSignature("owner()")
        );

        if (success && data.length == 32) {
            address owner = abi.decode(data, (address));
            return owner == potentialOwner;
        }

        return false;
    }
}
