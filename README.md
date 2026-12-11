# MultiSigWallet - Secure Multisignature Wallet (Foundry)

A production-ready multi-signature wallet smart contract built with Foundry and OpenZeppelin ReentrancyGuard.

## Project Structure

```
MultiSigWallet/
├── src/
│   └── MultiSigWallet.sol
├── test/
│   └── MultiSigWallet.t.sol
├── script/
│   └── MultiSigWallet.s.sol
├── lib/
│   ├── forge-std/
│   └── openzeppelin-contracts/
├── foundry.toml
├── .env.example
└── README.md
```

## Features

- Multiple owners with configurable confirmation threshold
- Submit / Confirm / Revoke / Execute transaction lifecycle
- ETH transfers + arbitrary contract calls
- Reentrancy protection on execution
- Custom errors & comprehensive events
- Full access control (only owners)
- Duplicate confirmation prevention
- Failed external call handling
- Deposit tracking via `receive()`

## Prerequisites (Windows WSL / Ubuntu)

```bash
curl -L https://foundry.paradigm.xyz | bash
source ~/.bashrc
foundryup
forge --version
```

## Setup

```bash
cd MultiSigWallet
# Dependencies are already present in lib/
# If needed:
# forge install foundry-rs/forge-std --no-commit
# forge install OpenZeppelin/openzeppelin-contracts --no-commit

cp .env.example .env
# Edit .env with PRIVATE_KEY, SEPOLIA_RPC_URL, etc.
```

## Build & Test

```bash
forge build
forge test
forge test -vvv
forge test --gas-report
forge test --fuzz-runs 1000
```

## Architecture Overview

### Owners & Threshold
- Owners are set at construction (no zero addresses, no duplicates).
- `numConfirmationsRequired` must be `1 <= required <= owners.length`.

### Transaction Lifecycle
1. **Submit** – Any owner proposes a tx (`to`, `value`, `data`).
2. **Confirm** – Owners add their confirmation (no duplicates).
3. **Revoke** – An owner can remove their confirmation before execution.
4. **Execute** – Once confirmations ≥ threshold, any owner can execute.
   - Marked as executed first (checks-effects-interactions + nonReentrant).
   - External call is performed; reverts on failure.

### Security Considerations
- Only owners can submit / confirm / revoke / execute.
- Cannot execute before threshold or after already executed.
- ReentrancyGuard on `executeTransaction`.
- External call success is checked; failed calls revert the whole tx.
- Custom errors for gas efficiency and clarity.
- No owner management functions after deployment (immutable owners for simplicity & security). For dynamic owners consider a more advanced Safe-like design.

## Local Deployment (Anvil)

```bash
# Terminal 1
anvil

# Terminal 2
export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
forge script script/MultiSigWallet.s.sol:MultiSigWalletScript \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast -vvvv
```

## Sepolia Deployment

```bash
source .env
forge script script/MultiSigWallet.s.sol:MultiSigWalletScript \
  --rpc-url $SEPOLIA_RPC_URL \
  --broadcast \
  --verify \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  -vvvv
```

## Manual Verification

```bash
forge verify-contract <ADDRESS> src/MultiSigWallet.sol:MultiSigWallet \
  --chain sepolia \
  --etherscan-api-key $ETHERSCAN_API_KEY \
  --constructor-args $(cast abi-encode "constructor(address[],uint256)" "[0x...,0x...,0x...]" 2)
```

## License

MIT
