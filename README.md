# Smart Contract Public Utility Billing and Energy Conservation System

## Overview

This system provides a comprehensive blockchain-based solution for public utility billing and energy conservation management. It consists of five interconnected smart contracts that handle meter data collection, usage-based billing, conservation incentives, demand response programs, and renewable energy integration.

## System Architecture

### 1. Smart Meter Data Collection Contract (`smart-meter-data.clar`)
- Automatically collects energy and water usage data from smart meters
- Stores timestamped consumption readings
- Validates meter authenticity and data integrity
- Supports multiple utility types (electricity, water, gas)

### 2. Usage-Based Billing Contract (`usage-billing.clar`)
- Generates utility bills based on actual consumption data
- Implements tiered pricing structures
- Calculates bills automatically from meter readings
- Supports different rate schedules and customer types

### 3. Energy Conservation Incentive Contract (`conservation-incentives.clar`)
- Rewards customers for reducing energy and water consumption
- Tracks conservation goals and achievements
- Distributes incentive payments automatically
- Maintains conservation leaderboards and statistics

### 4. Demand Response Program Contract (`demand-response.clar`)
- Automatically adjusts energy usage during peak demand periods
- Prevents blackouts through load management
- Coordinates with smart devices for automatic adjustments
- Provides compensation for participation

### 5. Renewable Energy Integration Contract (`renewable-integration.clar`)
- Credits customers for generating renewable energy
- Tracks energy fed back into the grid
- Manages net metering calculations
- Handles renewable energy certificates

## Key Features

- **Real-time Data Processing**: Handles live meter data with timestamp validation
- **Automated Billing**: Eliminates estimated bills with actual usage-based calculations
- **Conservation Rewards**: Incentivizes energy and water conservation through token rewards
- **Grid Stability**: Maintains grid stability through demand response programs
- **Renewable Integration**: Seamlessly integrates customer-generated renewable energy

## Data Structures

### Meter Reading
- `meter-id`: Unique identifier for each smart meter
- `customer-id`: Associated customer account
- `utility-type`: Type of utility (electricity, water, gas)
- `reading-value`: Consumption amount
- `timestamp`: When the reading was taken
- `validated`: Whether the reading has been verified

### Customer Account
- `customer-id`: Unique customer identifier
- `account-status`: Active, suspended, or closed
- `rate-class`: Residential, commercial, or industrial
- `conservation-tier`: Current conservation level
- `renewable-capacity`: Installed renewable generation capacity

### Billing Period
- `period-id`: Unique billing period identifier
- `start-date`: Period start timestamp
- `end-date`: Period end timestamp
- `rate-schedule`: Applicable rates for the period

## Usage Examples

### Recording Meter Data
\`\`\`clarity
(contract-call? .smart-meter-data record-reading
u12345 ;; meter-id
u67890 ;; customer-id
"electricity" ;; utility-type
u1250 ;; reading-value (kWh)
u1704067200) ;; timestamp
\`\`\`

### Generating Bill
\`\`\`clarity
(contract-call? .usage-billing generate-bill
u67890 ;; customer-id
u202401 ;; period-id
u1250) ;; total-usage
\`\`\`

### Claiming Conservation Reward
\`\`\`clarity
(contract-call? .conservation-incentives claim-reward
u67890 ;; customer-id
u15) ;; percentage-saved
\`\`\`

## Installation and Deployment

1. Install Clarinet CLI
2. Clone this repository
3. Run \`clarinet check\` to validate contracts
4. Run \`npm test\` to execute test suite
5. Deploy using \`clarinet deploy\`

## Testing

The system includes comprehensive tests using Vitest:
- Unit tests for each contract function
- Integration tests for cross-contract workflows
- Edge case and error condition testing
- Performance and gas optimization tests

## Security Considerations

- All meter data is validated before storage
- Access controls prevent unauthorized modifications
- Rate calculations are transparent and auditable
- Conservation rewards have anti-gaming mechanisms
- Renewable energy credits are tamper-proof

## Future Enhancements

- Integration with IoT devices for automated demand response
- Machine learning for consumption prediction
- Carbon credit trading capabilities
- Multi-utility support expansion
- Mobile app integration

## License

MIT License - See LICENSE file for details
