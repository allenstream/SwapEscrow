# SwapEscrow

An on-chain escrow system for atomic tokenized currency swaps between users or decentralized exchanges on the Stacks blockchain, ensuring simultaneous asset delivery with no counterparty risk.

## Overview

SwapEscrow is a trustless escrow smart contract written in Clarity that enables secure peer-to-peer token exchanges. The contract facilitates atomic swaps between two parties, guaranteeing that either both parties receive their expected tokens or neither party loses their assets. This eliminates counterparty risk in decentralized token exchanges.

## Features

- **Atomic Swaps**: Ensures simultaneous delivery of assets or complete rollback
- **SIP-010 Compatible**: Works with any token following the SIP-010 fungible token standard
- **Time-Locked Escrows**: Configurable expiration blocks for swap cancellation
- **Zero Counterparty Risk**: Smart contract holds initiator's tokens until swap execution or expiration
- **Trustless Execution**: No intermediaries required; fully automated on-chain settlement
- **User Tracking**: Maintains swap count for each participant
- **Pausable Contract**: Admin controls for emergency situations
- **Status Management**: Track swap lifecycle (pending, completed, cancelled)

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity v3
- **Token Standard**: SIP-010 Fungible Token
- **Contract Version**: 1.0.0

### Contract Architecture

The SwapEscrow contract consists of:

- **Data Storage**: Maps for swap details and user statistics
- **SIP-010 Trait**: Ensures compatibility with standard fungible tokens
- **State Management**: Tracks swap status throughout lifecycle
- **Access Control**: Owner-only admin functions and participant verification

### Data Structures

**Swap Object**:
```clarity
{
  initiator: principal,
  counterparty: principal,
  initiator-token: principal,
  counterparty-token: principal,
  initiator-amount: uint,
  counterparty-amount: uint,
  expiration-block: uint,
  status: (string-ascii 20),
  created-at: uint
}
```

**Swap Statuses**:
- `pending`: Swap created, awaiting counterparty execution
- `completed`: Swap successfully executed
- `cancelled`: Swap cancelled and refunded

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity runtime for development and testing
- Node.js (v14 or higher)
- Git

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd SwapEscrow
```

2. Navigate to the contract directory:
```bash
cd SwapEscrow_contract
```

3. Install dependencies (if any):
```bash
npm install
```

4. Run tests:
```bash
clarinet test
```

5. Check contract syntax:
```bash
clarinet check
```

## Usage Examples

### Creating a Swap

The initiator creates a swap by specifying the counterparty, tokens to exchange, amounts, and expiration period:

```clarity
;; Alice wants to swap 1000 TokenA for 500 TokenB with Bob
;; Swap expires in 144 blocks (~1 day)
(contract-call? .SwapEscrow create-swap
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; Bob's address
  .token-a                                       ;; Alice's token
  .token-b                                       ;; Bob's token
  u1000                                          ;; Alice sends 1000 TokenA
  u500                                           ;; Alice expects 500 TokenB
  u144                                           ;; Expires in 144 blocks
)
;; Returns: (ok u0) where u0 is the swap-id
```

### Executing a Swap

The counterparty executes the swap to complete the atomic exchange:

```clarity
;; Bob executes the swap to exchange tokens with Alice
(contract-call? .SwapEscrow execute-swap
  u0          ;; swap-id
  .token-b    ;; Bob's token (counterparty-token)
  .token-a    ;; Alice's token (initiator-token)
)
;; Returns: (ok true)
;; Result: Bob receives 1000 TokenA, Alice receives 500 TokenB
```

### Cancelling an Expired Swap

If the counterparty doesn't execute the swap before expiration, the initiator can cancel and reclaim their tokens:

```clarity
;; Alice cancels the swap after expiration to reclaim her tokens
(contract-call? .SwapEscrow cancel-swap
  u0        ;; swap-id
  .token-a  ;; initiator-token
)
;; Returns: (ok true)
;; Result: Alice receives her 1000 TokenA back
```

### Querying Swap Information

```clarity
;; Get swap details
(contract-call? .SwapEscrow get-swap u0)

;; Check user's total swap count
(contract-call? .SwapEscrow get-user-swap-count 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Check if swap is expired
(contract-call? .SwapEscrow is-swap-expired u0 stacks-block-height)

;; Check if swap can be executed
(contract-call? .SwapEscrow can-execute-swap u0 stacks-block-height)

;; Check if contract is paused
(contract-call? .SwapEscrow is-paused)

;; Get next available swap ID
(contract-call? .SwapEscrow get-next-swap-id)
```

## Contract Functions Documentation

### Public Functions

#### `create-swap`
Creates a new swap escrow and locks the initiator's tokens.

**Parameters**:
- `counterparty` (principal): Address of the swap counterparty
- `initiator-token` (trait): SIP-010 token contract the initiator is offering
- `counterparty-token` (trait): SIP-010 token contract the initiator expects
- `initiator-amount` (uint): Amount of tokens the initiator deposits
- `counterparty-amount` (uint): Amount of tokens the initiator expects
- `expiration-blocks` (uint): Number of blocks until swap expires

**Returns**: `(response uint uint)` - Swap ID on success

**Requirements**:
- Contract must not be paused
- Both amounts must be greater than 0
- Initiator and counterparty must be different addresses
- Expiration blocks must be greater than 0
- Initiator must have sufficient token balance and approval

#### `execute-swap`
Executes the swap, transferring tokens between both parties atomically.

**Parameters**:
- `swap-id` (uint): ID of the swap to execute
- `counterparty-token` (trait): Token contract for counterparty's tokens
- `initiator-token` (trait): Token contract for initiator's tokens

**Returns**: `(response bool uint)` - True on success

**Requirements**:
- Contract must not be paused
- Caller must be the swap counterparty
- Swap status must be "pending"
- Current block must be before expiration
- Token contracts must match swap details
- Counterparty must have sufficient balance and approval

#### `cancel-swap`
Cancels an expired swap and refunds the initiator's tokens.

**Parameters**:
- `swap-id` (uint): ID of the swap to cancel
- `initiator-token` (trait): Token contract for initiator's tokens

**Returns**: `(response bool uint)` - True on success

**Requirements**:
- Caller must be the swap initiator
- Swap status must be "pending"
- Token contract must match swap details
- Current block must be at or after expiration

#### `pause-contract`
Pauses the contract, preventing new swaps and executions.

**Returns**: `(response bool uint)` - True on success

**Requirements**:
- Caller must be the contract owner

#### `unpause-contract`
Unpauses the contract, allowing normal operations.

**Returns**: `(response bool uint)` - True on success

**Requirements**:
- Caller must be the contract owner

### Read-Only Functions

#### `get-swap`
Retrieves swap details by ID.

**Parameters**: `swap-id` (uint)

**Returns**: `(response (optional swap-object) uint)`

#### `get-user-swap-count`
Returns the total number of swaps a user has participated in.

**Parameters**: `user` (principal)

**Returns**: `(response uint uint)`

#### `is-paused`
Checks if the contract is currently paused.

**Returns**: `(response bool uint)`

#### `get-next-swap-id`
Returns the next available swap ID.

**Returns**: `(response uint uint)`

#### `is-swap-expired`
Checks if a swap has expired.

**Parameters**:
- `swap-id` (uint)
- `current-height` (uint)

**Returns**: `(response bool uint)`

#### `can-execute-swap`
Checks if a swap can currently be executed.

**Parameters**:
- `swap-id` (uint)
- `current-height` (uint)

**Returns**: `(response bool uint)`

## Deployment Guide

### Local Deployment (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy the contract:
```clarity
(contract-call? .SwapEscrow get-next-swap-id)
```

### Testnet Deployment

1. Configure your deployment settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deploy --testnet
```

### Mainnet Deployment

1. Review and configure `settings/Mainnet.toml`

2. Ensure thorough testing on testnet

3. Deploy to mainnet:
```bash
clarinet deploy --mainnet
```

4. Verify contract deployment on Stacks Explorer

## Security Notes

### Security Features

- **Atomic Execution**: Tokens are exchanged simultaneously or not at all
- **Escrow Protection**: Initiator tokens are locked in contract until swap completion or cancellation
- **Time-Based Security**: Expiration mechanism prevents indefinite token locking
- **Access Control**: Only authorized parties can execute or cancel swaps
- **Status Validation**: Prevents double-execution or manipulation of completed swaps
- **Token Verification**: Ensures correct token contracts are used during execution

### Best Practices

1. **Set Appropriate Expiration**: Choose expiration blocks that give counterparty sufficient time while not locking tokens too long (144 blocks ~1 day is recommended)

2. **Verify Token Contracts**: Always verify the token contract addresses before creating or executing swaps

3. **Check Balances**: Ensure both parties have sufficient balances before initiating swaps

4. **Monitor Expiration**: Initiators should monitor swap expiration to reclaim tokens if not executed

5. **Use Trusted Tokens**: Only create swaps with well-audited SIP-010 compliant tokens

6. **Test First**: Always test swaps on testnet before mainnet deployment

### Known Limitations

- Contract cannot be upgraded once deployed (consider proxy patterns for upgradability)
- No partial swap execution (all-or-nothing)
- No built-in price oracle (parties must agree on exchange rates off-chain)
- Requires both tokens to be SIP-010 compliant
- Gas fees are paid by transaction initiator (not split between parties)

### Error Codes

- `u100`: Owner-only function or contract paused
- `u101`: Swap not found
- `u102`: Swap already exists
- `u103`: Unauthorized caller
- `u104`: Swap expired
- `u105`: Swap not yet expired
- `u106`: Swap already completed
- `u107`: Swap already cancelled
- `u108`: Token transfer failed
- `u109`: Invalid amount (must be > 0)
- `u110`: Invalid counterparty (cannot swap with self)

## Project Structure

```
SwapEscrow/
├── README.md
├── .gitignore
└── SwapEscrow_contract/
    ├── Clarinet.toml
    ├── package.json
    ├── tsconfig.json
    ├── contracts/
    │   └── SwapEscrow.clar
    ├── settings/
    │   ├── Devnet.toml
    │   ├── Testnet.toml
    │   └── Mainnet.toml
    └── .vscode/
        ├── settings.json
        └── tasks.json
```

## Contributing

Contributions are welcome! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request with detailed description

## License

This project is provided as-is for educational and development purposes. Please review and audit the code thoroughly before using in production.

## Support

For issues, questions, or contributions, please open an issue in the repository.

## Acknowledgments

Built on the Stacks blockchain using Clarity smart contract language, leveraging the SIP-010 fungible token standard for maximum compatibility with the Stacks ecosystem.
