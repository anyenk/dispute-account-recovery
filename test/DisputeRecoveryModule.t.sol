// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/modules/DisputeRecoveryModule.sol";
import "../src/interfaces/IDisputeRecoveryModule.sol";
import "./mocks/Mocks.sol";

contract DisputeRecoveryModuleTest is Test {
    DisputeRecoveryModule public recoveryModule;
    MockArbitrator public arbitrator;
    MockSmartAccount public smartAccount;

    address public owner = address(0x1);
    address public claimant = address(0x2);
    address public newOwner = address(0x3);
    address public randomUser = address(0x4);

    bytes32 public evidenceHash = keccak256("ipfs://QmEvidence");

    uint256 public constant ARBITRATION_COST = 0.1 ether;
    uint256 public constant EXECUTION_DELAY = 1 days;

    // Rulings
    uint256 public constant RULING_REFUSE = 0;
    uint256 public constant RULING_CLAIMANT_WINS = 1;
    uint256 public constant RULING_DEFENDANT_WINS = 2;

    event RecoveryInitiated(
        uint256 indexed requestId,
        uint256 indexed disputeId,
        address indexed account,
        address claimant,
        address newOwner,
        bytes32 evidenceHash
    );

    event RecoveryExecuted(
        uint256 indexed requestId,
        address indexed account,
        address indexed newOwner
    );

    event RecoveryCancelled(uint256 indexed requestId, address indexed account);

    function setUp() public {
        // Deploy mock arbitrator
        arbitrator = new MockArbitrator();

        // Deploy recovery module
        recoveryModule = new DisputeRecoveryModule(
            address(arbitrator),
            "" // No extra data for mock
        );

        // Deploy mock smart account owned by 'owner'
        smartAccount = new MockSmartAccount(owner);

        // Fund test accounts
        vm.deal(claimant, 10 ether);
        vm.deal(owner, 10 ether);
        vm.deal(randomUser, 10 ether);
    }

    // ============ Initiate Recovery Tests ============

    function test_initiateRecovery_success() public {
        vm.prank(claimant);

        vm.expectEmit(true, true, true, true);
        emit RecoveryInitiated(1, 1, address(smartAccount), claimant, newOwner, evidenceHash);

        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        assertEq(requestId, 1);
        assertEq(disputeId, 1);

        IDisputeRecoveryModule.RecoveryRequest memory request = recoveryModule
            .getRecoveryRequest(requestId);

        assertEq(request.account, address(smartAccount));
        assertEq(request.claimant, claimant);
        assertEq(request.newOwner, newOwner);
        assertEq(request.evidenceHash, evidenceHash);
        assertEq(request.disputeId, disputeId);
        assertEq(uint256(request.status), uint256(IDisputeRecoveryModule.RecoveryStatus.Pending));
    }

    function test_initiateRecovery_refundsExcess() public {
        uint256 excessAmount = 0.05 ether;
        uint256 balanceBefore = claimant.balance;

        vm.prank(claimant);
        recoveryModule.initiateRecovery{value: ARBITRATION_COST + excessAmount}(
            address(smartAccount),
            newOwner,
            evidenceHash
        );

        uint256 balanceAfter = claimant.balance;
        assertEq(balanceBefore - balanceAfter, ARBITRATION_COST);
    }

    function test_initiateRecovery_revertsInsufficientFee() public {
        vm.prank(claimant);
        vm.expectRevert(DisputeRecoveryModule.InsufficientArbitrationFee.selector);
        recoveryModule.initiateRecovery{value: ARBITRATION_COST - 1}(
            address(smartAccount),
            newOwner,
            evidenceHash
        );
    }

    function test_initiateRecovery_revertsInvalidAccount() public {
        vm.prank(claimant);
        vm.expectRevert(DisputeRecoveryModule.InvalidAccount.selector);
        recoveryModule.initiateRecovery{value: ARBITRATION_COST}(
            address(0),
            newOwner,
            evidenceHash
        );
    }

    function test_initiateRecovery_revertsInvalidNewOwner() public {
        vm.prank(claimant);
        vm.expectRevert(DisputeRecoveryModule.InvalidNewOwner.selector);
        recoveryModule.initiateRecovery{value: ARBITRATION_COST}(
            address(smartAccount),
            address(0),
            evidenceHash
        );
    }

    // ============ Ruling Tests ============

    function test_rule_claimantWins() public {
        // Initiate recovery
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        // Arbitrator gives ruling
        arbitrator.giveRuling(disputeId, RULING_CLAIMANT_WINS);

        IDisputeRecoveryModule.RecoveryRequest memory request = recoveryModule
            .getRecoveryRequest(requestId);

        assertEq(uint256(request.status), uint256(IDisputeRecoveryModule.RecoveryStatus.Approved));
    }

    function test_rule_defendantWins() public {
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        arbitrator.giveRuling(disputeId, RULING_DEFENDANT_WINS);

        IDisputeRecoveryModule.RecoveryRequest memory request = recoveryModule
            .getRecoveryRequest(requestId);

        assertEq(uint256(request.status), uint256(IDisputeRecoveryModule.RecoveryStatus.Rejected));
    }

    function test_rule_refuseToArbitrate() public {
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        arbitrator.giveRuling(disputeId, RULING_REFUSE);

        IDisputeRecoveryModule.RecoveryRequest memory request = recoveryModule
            .getRecoveryRequest(requestId);

        // Refuse to arbitrate = no recovery
        assertEq(uint256(request.status), uint256(IDisputeRecoveryModule.RecoveryStatus.Rejected));
    }

    // ============ Execute Recovery Tests ============

    function test_executeRecovery_success() public {
        // Setup: initiate and get favorable ruling
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        arbitrator.giveRuling(disputeId, RULING_CLAIMANT_WINS);

        // Wait for execution delay
        vm.warp(block.timestamp + EXECUTION_DELAY + 1);

        // Execute
        vm.expectEmit(true, true, true, true);
        emit RecoveryExecuted(requestId, address(smartAccount), newOwner);

        recoveryModule.executeRecovery(requestId);

        // Verify ownership transferred
        assertEq(smartAccount.owner(), newOwner);

        IDisputeRecoveryModule.RecoveryRequest memory request = recoveryModule
            .getRecoveryRequest(requestId);
        assertEq(uint256(request.status), uint256(IDisputeRecoveryModule.RecoveryStatus.Executed));
    }

    function test_executeRecovery_revertsBeforeDelay() public {
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        arbitrator.giveRuling(disputeId, RULING_CLAIMANT_WINS);

        // Try to execute immediately (should fail)
        vm.expectRevert(DisputeRecoveryModule.ExecutionDelayNotPassed.selector);
        recoveryModule.executeRecovery(requestId);
    }

    function test_executeRecovery_revertsIfNotApproved() public {
        vm.prank(claimant);
        (uint256 requestId, ) = recoveryModule.initiateRecovery{value: ARBITRATION_COST}(
            address(smartAccount),
            newOwner,
            evidenceHash
        );

        // Try to execute while still pending
        vm.expectRevert(DisputeRecoveryModule.RecoveryNotApproved.selector);
        recoveryModule.executeRecovery(requestId);
    }

    function test_executeRecovery_anyoneCanExecute() public {
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        arbitrator.giveRuling(disputeId, RULING_CLAIMANT_WINS);
        vm.warp(block.timestamp + EXECUTION_DELAY + 1);

        // Random user can execute (permissionless after approval)
        vm.prank(randomUser);
        recoveryModule.executeRecovery(requestId);

        assertEq(smartAccount.owner(), newOwner);
    }

    // ============ Cancel Recovery Tests ============

    function test_cancelRecovery_byOwner() public {
        vm.prank(claimant);
        (uint256 requestId, ) = recoveryModule.initiateRecovery{value: ARBITRATION_COST}(
            address(smartAccount),
            newOwner,
            evidenceHash
        );

        vm.prank(owner);
        vm.expectEmit(true, true, false, false);
        emit RecoveryCancelled(requestId, address(smartAccount));

        recoveryModule.cancelRecovery(requestId);

        IDisputeRecoveryModule.RecoveryRequest memory request = recoveryModule
            .getRecoveryRequest(requestId);
        assertEq(uint256(request.status), uint256(IDisputeRecoveryModule.RecoveryStatus.Cancelled));
    }

    function test_cancelRecovery_revertsIfNotOwner() public {
        vm.prank(claimant);
        (uint256 requestId, ) = recoveryModule.initiateRecovery{value: ARBITRATION_COST}(
            address(smartAccount),
            newOwner,
            evidenceHash
        );

        vm.prank(randomUser);
        vm.expectRevert(DisputeRecoveryModule.OnlyAccountOwner.selector);
        recoveryModule.cancelRecovery(requestId);
    }

    function test_cancelRecovery_afterApproval() public {
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        arbitrator.giveRuling(disputeId, RULING_CLAIMANT_WINS);

        // Owner can still cancel even after approval (during delay)
        vm.prank(owner);
        recoveryModule.cancelRecovery(requestId);

        IDisputeRecoveryModule.RecoveryRequest memory request = recoveryModule
            .getRecoveryRequest(requestId);
        assertEq(uint256(request.status), uint256(IDisputeRecoveryModule.RecoveryStatus.Cancelled));
    }

    // ============ View Function Tests ============

    function test_getArbitrationCost() public view {
        assertEq(recoveryModule.getArbitrationCost(), ARBITRATION_COST);
    }

    function test_canExecuteRecovery() public {
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        // Before ruling
        assertFalse(recoveryModule.canExecuteRecovery(requestId));

        // After ruling, before delay
        arbitrator.giveRuling(disputeId, RULING_CLAIMANT_WINS);
        assertFalse(recoveryModule.canExecuteRecovery(requestId));

        // After delay
        vm.warp(block.timestamp + EXECUTION_DELAY + 1);
        assertTrue(recoveryModule.canExecuteRecovery(requestId));
    }

    function test_getRemainingExecutionDelay() public {
        vm.prank(claimant);
        (uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{
            value: ARBITRATION_COST
        }(address(smartAccount), newOwner, evidenceHash);

        arbitrator.giveRuling(disputeId, RULING_CLAIMANT_WINS);

        uint256 remaining = recoveryModule.getRemainingExecutionDelay(requestId);
        assertEq(remaining, EXECUTION_DELAY);

        // Half the delay passes
        vm.warp(block.timestamp + EXECUTION_DELAY / 2);
        remaining = recoveryModule.getRemainingExecutionDelay(requestId);
        assertEq(remaining, EXECUTION_DELAY / 2);

        // Full delay passes
        vm.warp(block.timestamp + EXECUTION_DELAY / 2 + 1);
        remaining = recoveryModule.getRemainingExecutionDelay(requestId);
        assertEq(remaining, 0);
    }
}
