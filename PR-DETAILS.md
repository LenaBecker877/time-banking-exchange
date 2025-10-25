## Summary

This PR introduces two smart contracts for a decentralized time banking system where community members exchange services using time as currency instead of money.

## Changes

### Contracts Added

**time-ledger.clar** (296 lines)
- Member registration and profile management
- Time credit accounting (earned and spent balances)
- Skill listing and availability toggles
- Service request and matching system
- Service lifecycle management (pending → accepted → completed)
- Credit gifting functionality
- Transaction history tracking
- Service rating and review system
- Member activation/deactivation

**community-coordinator.clar** (396 lines)
- Community project creation and coordination
- Project participation and hour contribution tracking
- Reputation system with aggregated ratings
- Community event management and RSVP
- Attendance tracking for events
- Dispute filing and mediation system
- Member onboarding with mentor assignment
- Community metrics tracking
- Impact measurement (projects completed, members onboarded)

### Key Features

**Equitable Exchange**
- One hour of any service equals one time credit
- No monetary transactions required
- Promotes dignity and equal valuation of all work

**Reciprocity System**
- Tracks both credits earned and spent per member
- Encourages balanced giving and receiving
- Prevents one-way dependencies

**Reputation & Trust**
- Service ratings from 1-5 stars
- Review system for completed services
- Aggregate reputation scores for members
- Tracks services provided/received and project participation

**Community Building**
- Group projects with multiple participants
- Social events beyond transactional exchanges
- Dispute resolution through mediation
- Structured onboarding for new members

**Accessibility**
- Designed for elderly, disabled, and marginalized members
- Non-monetary participation model
- Community support through credit gifting
- Transparent on-chain record keeping

## Technical Details

- **Language**: Clarity smart contracts
- **Lines of Code**: 692 total (296 + 396)
- **Data Structures**: Maps for members, services, transactions, projects, events, disputes
- **Access Control**: Transaction sender validation and role-based permissions
- **State Management**: Data variables for IDs, counters, and metrics

## Testing

Contracts pass `clarinet check` with warnings only for unchecked input parameters (acceptable for MVP).

## Impact

This system enables communities to:
- Exchange services without money
- Build stronger social connections
- Support vulnerable members
- Track community impact and engagement
- Foster mutual aid and resilience
