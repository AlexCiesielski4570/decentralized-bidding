## Overview

This PR introduces a comprehensive decentralized bidding platform built on Clarity smart contracts. The implementation focuses on transparent, secure, and automated auction management.

## Changes

### Smart Contracts

#### Bidding Vault (`bidding-vault.clar`)
A fully-featured auction vault contract providing:

**Core Functionality:**
- **Auction Creation**: Create auctions with customizable reserve prices and durations
- **Bid Management**: Place bids with automatic validation and minimum increment enforcement
- **Automated Refunds**: Automatic refund system for outbid participants
- **Secure Settlement**: Protected claim mechanism with platform fee distribution
- **Auction Control**: Manual and automatic auction ending capabilities

**Key Features:**
- 249 lines of production-ready Clarity code
- STX custody and transfer management
- Platform fee system (configurable, default 2%)
- Comprehensive auction state tracking
- Bid history recording with timestamps
- Multiple data structures for efficient querying

**Data Structures:**
- Auction metadata with status tracking
- Individual bid records
- User balance tracking
- Bid count aggregation
- Platform fee accumulation

**Security Measures:**
- Access control for privileged operations
- Validation of auction states and bid amounts
- Protection against premature settlements
- Reentrancy-safe fund transfers
- Owner-only administrative functions

**Read-Only Functions:**
- Auction information retrieval
- Bid history queries
- Balance checking
- Platform fee inspection
- Auction activity status verification

## Technical Details

**Language:** Clarity  
**Lines of Code:** 249  
**Contract Count:** 1  
**External Dependencies:** None  

## Testing

The contract passes `clarinet check` with only informational warnings about string inputs (expected behavior for user-provided auction metadata).

## Benefits

- **Transparency**: All bids and auctions recorded immutably on-chain
- **Security**: Decidable Clarity language prevents common vulnerabilities
- **Efficiency**: Gas-optimized operations and data structures
- **Flexibility**: Configurable parameters for different use cases
- **Trustless**: No intermediaries required for auction execution

## Future Enhancements

- Multi-asset auction support (beyond STX)
- Advanced bidding strategies (reserve price concealment, Dutch auctions)
- Oracle integration for real-world asset verification
- Bulk auction operations
- Enhanced notification mechanisms
