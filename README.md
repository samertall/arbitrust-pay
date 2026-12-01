# ArbiTrust Pay

Pre-build MVP for milestone-based escrow for freelancers and SMEs, targeting Arbitrum.

[Live interactive simulation](https://arbitrust-pay-samertalls-projects.vercel.app)

## Contents
- `index.html` — standalone browser-based escrow simulation; no real funds or wallet connection.
- `contracts/ArbiTrustEscrow.sol` — initial single-milestone ERC-20 contract source; not compiled, audited or deployed.

## Run
Open `index.html` in a modern browser. The prototype models funding, delivery evidence, approval, refunds and disputes using illustrative balances.

## Buildathon plan
Substantive development during the official event: contract tests and security review, wallet integration, supported stablecoin selection, on-chain deployment and end-to-end demonstration. This repository is a pre-event baseline, not a final entry. Never use the contract with real funds without independent security review.
