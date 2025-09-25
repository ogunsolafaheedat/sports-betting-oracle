# Sports Betting Oracle Platform

## Overview
Decentralized sports betting platform with oracle-fed results and automated payout distribution for transparent and fair sports wagering.

## Key Features
- **Betting Pool Management**: Create and manage liquidity pools for sports betting
- **Sports Event Integration**: Comprehensive event scheduling with team/league data
- **Oracle Result System**: Multi-oracle result verification and consensus
- **Dynamic Odds**: Real-time odds calculation based on betting volume
- **Automated Payouts**: Smart contract-based winnings distribution
- **Bettor Statistics**: Comprehensive user performance tracking

## Smart Contract Features
- **539 lines** of comprehensive Clarity code
- **9 public functions** for betting operations and pool management
- **6 read-only functions** for data access and statistics
- **2 private functions** for calculations and updates
- **8 data maps** covering pools, events, bets, and oracle data

## Core Functions
- `create-betting-pool`: Pool creation with liquidity and house edge parameters
- `provide-liquidity`: Liquidity provision with share calculation
- `create-sports-event`: Sports event setup with team and timing data
- `place-bet`: Secure bet placement with odds validation
- `submit-event-result`: Oracle result submission with verification
- `settle-bet`: Automated payout processing for winning bets

## Betting Features
- **Multiple bet types**: Moneyline, spread, totals, and prop bets
- **Liquidity management**: Pool-based liquidity with provider rewards
- **2.5% platform fee** with transparent calculation
- **Real-time odds** adjustment based on betting activity
- **Oracle integration** for verified sports results

## Testing & Validation
- ✅ Contract syntax validation passed
- ✅ All betting workflows implemented
- ✅ Oracle integration and result verification
- ✅ Automated payout system validated

This implementation provides a solid foundation for decentralized sports betting with oracle-powered transparency and automated operations.