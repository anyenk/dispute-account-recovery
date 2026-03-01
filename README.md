# Dispute Account Recovery

**Trustless smart account recovery using decentralized dispute resolution.**

> Presented at EthCC 2025

## Overview

This module enables smart account recovery without requiring pre-established trust relationships. Instead of relying on centralized custodians or social recovery guardians, it uses decentralized dispute resolution (e.g., [Kleros](https://kleros.io)) where randomly-selected, economically-incentivized jurors evaluate recovery claims.

### How It Works

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   User      │    │   Submit    │    │   Juror     │    │  Dispute    │    │  Recovery   │
│ Loses Key   │───▶│  Evidence   │───▶│ Selection   │───▶│ Resolution  │───▶│  Executed   │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
```

1. **Claimant** initiates recovery with evidence (identity proof, transaction history, etc.)
2. **Arbitrator** creates dispute and randomly selects jurors from global pool
3. **Jurors** review evidence and vote (incentivized by staking mechanism)
4. **If approved**, recovery executes after a delay period (allowing owner to cancel)
5. **Ownership** transfers to the new address

### Security Model

The security relies on game-theoretic principles:

- **Schelling Points**: Jurors converge on truth because voting with the majority earns rewards
- **Economic Stakes**: Jurors stake tokens; incoherent votes (against majority) lose stake
- **Random Selection**: Jurors are randomly selected, making collusion impractical
- **Appeal Mechanism**: Losing party can appeal with more jurors (cost scales exponentially)
- **Execution Delay**: Legitimate owners can cancel recovery during the delay period

## Installation

```bash
# Clone the repository
git clone https://github.com/anyenk/dispute-account-recovery.git
cd dispute-account-recovery

# Install dependencies
forge install

# Build
forge build

# Test
forge test
```

## Usage

### Initiating Recovery

```solidity
// Get arbitration cost
uint256 cost = recoveryModule.getArbitrationCost();

// Initiate recovery with evidence
(uint256 requestId, uint256 disputeId) = recoveryModule.initiateRecovery{value: cost}(
    smartAccountAddress,    // Account to recover
    newOwnerAddress,        // Proposed new owner
    evidenceHash            // IPFS hash of evidence bundle
);
```

### Executing Recovery

```solidity
// After favorable ruling and execution delay
if (recoveryModule.canExecuteRecovery(requestId)) {
    recoveryModule.executeRecovery(requestId);
}
```

### Cancelling Recovery (Current Owner)

```solidity
// Current owner can cancel at any time before execution
recoveryModule.cancelRecovery(requestId);
```

## Contracts

| Contract | Description |
|----------|-------------|
| `DisputeRecoveryModule` | Main recovery module implementing ERC-792 IArbitrable |
| `IDisputeRecoveryModule` | Interface for the recovery module |
| `IArbitrator` | Kleros-compatible arbitrator interface (ERC-792) |
| `IArbitrable` | Interface for arbitrable contracts (ERC-792) |

## Configuration

The module is configured at deployment with:

```solidity
constructor(
    address _arbitrator,           // Kleros arbitrator address
    bytes memory _arbitratorExtraData  // Subcourt ID, juror count, etc.
)
```

### Arbitrator Extra Data

For Kleros, the extra data encodes:
- **Subcourt ID**: Which court handles the dispute
- **Number of jurors**: Initial juror count (typically 3)

Example for General Court with 3 jurors:
```solidity
bytes memory extraData = abi.encodePacked(uint96(0), uint96(3));
```

## Evidence Guidelines

For jurors to make informed decisions, evidence should include:

1. **Identity Proof**: Government ID, biometric verification, or web-of-trust attestations
2. **Ownership History**: Past transactions signed by the account
3. **Recovery Context**: Explanation of how access was lost
4. **Supporting Documents**: Any additional proof of ownership

Evidence is typically stored on IPFS and referenced by hash.

## Deployment

### Testnet (Sepolia)

```bash
forge script script/Deploy.s.sol:DeployScript \
    --rpc-url $SEPOLIA_RPC_URL \
    --broadcast \
    --verify
```

### Mainnet

```bash
forge script script/Deploy.s.sol:DeployScript \
    --rpc-url $MAINNET_RPC_URL \
    --broadcast \
    --verify \
    --slow
```

## Testing

```bash
# Run all tests
forge test

# Run with verbosity
forge test -vvv

# Run specific test
forge test --match-test test_executeRecovery_success

# Gas report
forge test --gas-report
```

## Integrations

### ERC-4337 Accounts

The module works with standard ERC-4337 accounts that implement `transferOwnership(address)`. For custom account implementations, extend `DisputeRecoveryModule` and override:

```solidity
function _transferOwnership(address account, address newOwner) internal virtual;
function _isAccountOwner(address account, address potentialOwner) internal view virtual;
```

### Safe (Gnosis Safe)

For Safe integration, the module should be installed as a Safe Module with appropriate permissions.

## Tradeoffs

| Aspect | Dispute Resolution | Centralized | Social Recovery |
|--------|-------------------|-------------|-----------------|
| Speed | Days-weeks | Hours | Hours |
| Trust Model | Economic incentives | Single custodian | Known guardians |
| Privacy | Pseudonymous | KYC required | Guardians know you |
| Setup | Deploy module | Account + ID | Recruit guardians |

**Best for**: Users without reliable guardians, privacy-conscious users, high-value accounts needing additional security.

## License

MIT

## Contributing

Contributions welcome! Please open an issue or PR.

## Resources

- [Kleros Documentation](https://docs.kleros.io/)
- [ERC-792: Arbitration Standard](https://eips.ethereum.org/EIPS/eip-792)
- [ERC-4337: Account Abstraction](https://eips.ethereum.org/EIPS/eip-4337)
- [Safe Modules](https://docs.safe.global/advanced/smart-account-modules)
