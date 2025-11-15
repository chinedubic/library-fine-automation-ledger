# Library Fine Automation Ledger

## Overview

The Library Fine Automation Ledger is a blockchain-based system designed to automate the calculation, tracking, and settlement of fines for overdue library materials. Built on the Stacks blockchain using Clarity smart contracts, this system provides a transparent, efficient, and trustless solution for library fine management.

## Problem Statement

Traditional library fine systems often face challenges including:
- Manual tracking of overdue items and fine calculations
- Delays in payment processing and reconciliation
- Lack of transparency in fine calculations
- Administrative overhead in managing fine records
- Limited payment options for patrons

## Solution

This smart contract system automates the entire fine management process through two core contracts:

### 1. Fine Registry Contract
Maintains a comprehensive ledger of overdue items and their associated penalties, including:
- Item tracking with unique identifiers
- Automatic fine calculation based on overdue duration
- Fine status management (pending, paid, waived)
- Patron account management
- Grace period handling

### 2. Payment Settlement Contract
Handles automated fine payments using cryptocurrency tokens or stablecoins, providing:
- Multiple payment method support
- Automatic payment processing
- Payment history tracking
- Refund capabilities for overpayments
- Settlement reconciliation

## Key Features

- **Automated Fine Calculation**: Fines are calculated automatically based on overdue duration and item type
- **Transparent Record Keeping**: All transactions and fine records are stored immutably on the blockchain
- **Flexible Payment Options**: Support for various cryptocurrency payment methods
- **Real-time Updates**: Instant updates to fine status upon payment
- **Patron Account Management**: Track multiple items and fines per patron
- **Grace Periods**: Configurable grace periods before fines begin accruing
- **Administrative Controls**: Contract owner can adjust rates and waive fines when appropriate

## Technical Architecture

### Smart Contracts

#### fine-registry.clar
- Manages overdue item registration
- Calculates daily fine amounts
- Tracks fine status and history
- Provides patron account lookups
- Handles fine adjustments and waivers

#### payment-settlement.clar
- Processes fine payments
- Manages payment methods
- Tracks payment history
- Handles refunds and settlements
- Provides payment verification

### Data Structures

The system uses efficient Clarity data structures including:
- Maps for patron accounts and fine records
- Tuples for structured data storage
- Principal-based access control
- Numeric calculations for fine amounts

## Use Cases

1. **Public Libraries**: Automate fine collection for overdue books and materials
2. **Academic Institutions**: Manage fines for borrowed equipment and library resources
3. **Rental Services**: Track and collect fees for overdue items
4. **Community Organizations**: Transparent fine management for shared resources

## Benefits

- **For Libraries**: Reduced administrative overhead, automated tracking, transparent records
- **For Patrons**: Clear fine calculations, flexible payment options, instant payment confirmation
- **For Administrators**: Easy oversight, automated reconciliation, audit trails

## Getting Started

### Prerequisites

- Clarinet CLI installed
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Installation

```bash
# Clone the repository
git clone https://github.com/chinedubic/library-fine-automation-ledger.git

# Navigate to the project directory
cd library-fine-automation-ledger

# Install dependencies
npm install

# Check contracts
clarinet check
```

### Testing

```bash
# Run contract tests
clarinet test

# Run specific test file
clarinet test tests/fine-registry_test.ts
```

### Deployment

```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Contract Functions

### Fine Registry

- `register-overdue-item`: Register a new overdue item
- `calculate-fine`: Calculate current fine amount
- `get-patron-fines`: Retrieve all fines for a patron
- `update-fine-status`: Update payment status
- `waive-fine`: Administrative function to waive fines

### Payment Settlement

- `process-payment`: Process fine payment
- `verify-payment`: Verify payment completion
- `get-payment-history`: Retrieve payment records
- `issue-refund`: Process overpayment refunds

## Configuration

Fine rates, grace periods, and payment methods can be configured in the contract deployment or through administrative functions.

## Security Considerations

- Only authorized addresses can register overdue items
- Payment verification prevents double-spending
- Administrative functions restricted to contract owner
- All state changes are immutable and auditable

## Future Enhancements

- Integration with library management systems
- Mobile app for patron payments
- Automated email notifications
- Multi-currency support
- Bulk payment processing
- Fine amnesty programs

## Contributing

Contributions are welcome! Please feel free to submit issues or pull requests.

## License

MIT License - See LICENSE file for details

## Support

For questions or support, please open an issue on GitHub or contact the development team.

## Acknowledgments

Built with Clarinet and the Stacks blockchain ecosystem.
