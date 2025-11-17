
A blockchain-based cooperative transportation system where community members own and govern a fleet of buses through token-based voting and revenue distribution.

## Overview

This smart contract manages a community-owned bus fleet where token holders participate in governance decisions and receive proportional revenue shares from fleet operations. The system handles vehicle registration, token distribution, voting on operational matters, revenue collection, and dividend distribution.

## Core Features

### Token Ownership
- Fixed supply of governance tokens representing fleet ownership
- Initial token distribution to founding members
- Transfer tokens between members
- Track individual ownership stakes

### Fleet Management
- Register new buses with identification numbers and capacity
- Track vehicle operational status (active/inactive/maintenance)
- Monitor total miles driven per vehicle
- Record maintenance history and costs

### Governance System
- Create proposals for fleet expansion, route changes, fare adjustments
- Token-weighted voting on all proposals
- Minimum quorum requirements for valid decisions
- Time-bound voting periods
- Automatic proposal execution after approval

### Revenue Management
- Record daily revenue from each bus
- Track operational expenses (fuel, maintenance, driver wages)
- Calculate net profits per operating period
- Distribute dividends proportional to token ownership
- Maintain reserve fund for emergencies

### Member Benefits
- Claim dividend payments based on ownership percentage
- Vote on strategic decisions
- View fleet performance metrics
- Access revenue reports

## Technical Architecture

### Data Structures
- **Members**: Token balances and dividend claims
- **Vehicles**: Bus details, status, and performance metrics
- **Proposals**: Governance votes with metadata
- **Revenue Records**: Income and expense tracking
- **Dividends**: Claimable amounts per member

### Key Functions
- `initialize-cooperative`: Set up initial parameters
- `register-vehicle`: Add new bus to fleet
- `record-trip`: Log completed trips and revenue
- `submit-proposal`: Create governance vote
- `cast-vote`: Participate in decision-making
- `distribute-dividends`: Calculate and allocate profits
- `claim-dividend`: Withdraw earned revenue share
- `transfer-tokens`: Move ownership between members

## Usage

Members participate by holding tokens, voting on proposals, and claiming their share of operational profits. The cooperative operates transparently with all transactions and decisions recorded on-chain.

## Configuration

- Total token supply: Configurable at initialization
- Minimum quorum: 51% of tokens for valid proposals
- Voting period: 7 days (adjustable via governance)
- Dividend distribution: Monthly or per operational cycle
- Maintenance threshold: Automatic status updates based on mileage

## Security Features

- Owner-only administrative functions
- Proposal expiration to prevent stale votes
- Balance checks before transfers
- Claim validation to prevent double-spending
- State validation for vehicle operations
