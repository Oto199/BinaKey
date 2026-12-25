# BinaKey · ბინა ნდობით

**Pay for what's built, not for promises.** A milestone escrow for off-plan apartments on Ethereum.

🏆 **1st place** at the HIGGS × TSU Ethereum & Smart Contracts Demo Day, December 2026 ([certificate](docs/certificate.webp))

[![License: MIT](https://img.shields.io/badge/license-MIT-d0603f.svg)](LICENSE)
![Solidity 0.8.34](https://img.shields.io/badge/Solidity-0.8.34-363636.svg)
![Foundry](https://img.shields.io/badge/built%20with-Foundry-f4ede6.svg)
![Tests: 53 passing](https://img.shields.io/badge/tests-53%20passing-2ea44f.svg)
![Network: Sepolia](https://img.shields.io/badge/network-Sepolia-6b7bd6.svg)

**Live app:** [oto199.github.io/BinaKey](https://oto199.github.io/BinaKey/) · Sepolia testnet · unaudited

![BinaKey web app showing a demo building under construction](docs/screenshot.jpg)

## The problem

Most new apartments in Georgia are bought off-plan. Buyers pay the developer years before the keys exist, and the money goes straight to the developer with no link to construction progress. If the project stalls, buyers are left with a half-built shell and years in court.

## How BinaKey works

Buyers pay into a smart contract, not to the developer. The money is released in four stages, and each release needs two keys:

1. **The inspector approves** the stage. The hash of the inspection report is stored on-chain as evidence.
2. **The buyers don't object.** A review window opens; buyers holding 50% of the deposits can block the release.

If the developer misses a stage deadline, anyone can mark the project failed, and every buyer claims their pro-rata share of everything still locked. Nobody can stop it, not even the operator.

| Stage | Share |
| --- | --- |
| Foundation | 20% |
| Frame | 30% |
| Roof & facade | 30% |
| Keys | 20% |

```mermaid
stateDiagram-v2
    [*] --> Selling
    Selling --> Building: closeSales() and goal reached
    Selling --> Failed: closeSales() and goal missed
    state Building {
        [*] --> Pending
        Pending --> UnderReview: approveStage(reportHash), inspector only
        UnderReview --> Pending: buyers holding 50% object()
        UnderReview --> Released: releaseStage() after the review window
        Released --> Pending: next stage
    }
    Building --> Completed: after stage 4
    Building --> Failed: markFailed() after a missed deadline
    Failed --> [*]: claimRefund(), each buyer
    Completed --> [*]
```

## Roles

| Role | Can do |
| --- | --- |
| Buyer | `reserve(unitId)`, `object()` during a review, `claimRefund()` after a failure |
| Inspector | `approveStage(reportHash)` |
| Developer | `withdraw()` released funds |
| Anyone | `closeSales()`, `releaseStage()` after review, `markFailed()` after a missed deadline |

## Contracts

| Contract | What it does | Sepolia |
| --- | --- | --- |
| `ApartmentEscrow` | Holds deposits; runs sales, stages, objections, releases, withdrawals and refunds | one per building, e.g. [`0xA0dD…5995`](https://sepolia.etherscan.io/address/0xA0dD760828Dd157D6cdecDA54a051Aaaf3cb5995#code) |
| `ReservationNFT` | Soulbound ERC-721 reservation receipt; mints only for registered escrows (ERC-165 check) | [`0xC97e…11b7`](https://sepolia.etherscan.io/address/0xC97e9F97A2aDfa3eF0714D8F53CC7B85462f11b7#code) |
| `TestGEL` | ERC-20 test lari with a faucet | [`0x689f…8EE7`](https://sepolia.etherscan.io/address/0x689fF140ad036D73c06150A3530F22c851ca8EE7#code) |

All contracts are verified on Etherscan. Open any building in the app with `?escrow=<address>`.

## Security and testing

- **Checks-effects-interactions + `nonReentrant`** on every function that moves money, proven by a test in which an attacker token tries to re-enter `claimRefund`.
- **Pull over push:** each buyer claims their own refund and the developer withdraws; no loops over buyers.
- **Deposit-weighted veto:** votes count by money paid in, so extra wallets add nothing (Sybil resistance).
- **The inspector is treated as an untrusted oracle:** an approval alone never releases money.
- **No proxy, on purpose:** the rules buyers paid under can never change.
- **Gas:** the five small `Stage` fields are packed into one storage slot.

**53 tests, all passing:** 50 unit tests (every happy path and every revert, plus a 1,000-run fuzz test of the refund math), 2 reentrancy tests, and an invariant suite with 4 invariants (token balance matches the books, the developer is never paid more than released, refunds never exceed the pool, final states stay consistent).

> ⚠️ Unaudited and for testnet only. Before real money: an independent audit, a bug bounty and a lari stablecoin.

## Run it

Requires [Foundry](https://book.getfoundry.sh/) and Node 20+. The repo includes a dev container, so it also runs in GitHub Codespaces.

```bash
git clone --recursive https://github.com/Oto199/BinaKey.git
cd BinaKey
forge build
forge test                        # 53 tests

bash scripts/local-demo.sh        # plays the whole story on a local anvil chain

cd web && npm install && npm run dev
# open http://localhost:5173/?rpc=http://127.0.0.1:8545&escrow=<printed address>
```

Deploy a fresh demo building on Sepolia (needs `.env` from `.env.example` and a Foundry keystore named `deployer`):

```bash
bash scripts/deploy-demo.sh <saleMin> <reviewMin> <stageMin> <label>
```

## Tech stack

Solidity 0.8.34 · OpenZeppelin 5 · Foundry (forge, cast, anvil) · React 19 · TypeScript · Vite · viem · motion · MetaMask · GitHub Codespaces · GitHub Pages

## Project structure

```
src/        ApartmentEscrow, ReservationNFT, TestGEL, IApartmentEscrow
test/       unit, fuzz, reentrancy and invariant tests
script/     DeployBinaKey.s.sol (per-chain config, keystore deploy)
scripts/    local demo, demo deploys, site publishing
web/        React + viem front-end
```

## Business model

The developer pays a 0.5–1% protection fee on sales for a "BinaKey protected" badge, because protected apartments sell faster. Buyers pay nothing. Later revenue: a share of inspection fees from an inspector marketplace, and partnerships with banks and insurers.

## Built from the course

Built solo by [Otar Kantidze](https://github.com/Oto199) for the HIGGS × TSU *Ethereum & Smart Contracts* course (lecturer: Xavier Leprêtre, B9lab).

| Lesson | Where it shows in BinaKey |
| --- | --- |
| 1 · Hashes, signatures, Sybil | Report stored as its keccak256 hash; votes weighted by money |
| 2 · Why Ethereum | Refunds work even if the developer and the operator disappear |
| 3 · First contract in Remix | Verified source opens in Remix from Etherscan |
| 4 · Foundry | forge, anvil and cast throughout |
| 5 · Solidity deep dive | Enum state machine, custom errors, events, modifiers, deadlines |
| 6 · Testing | 53 tests, fuzzing, expectEmit, mockCallRevert |
| 7 · Security | CEI + nonReentrant, pull over push, the attacker test |
| 8 · Token standards | ERC-20 payments, soulbound ERC-721, ERC-165 |
| 9 · Deployment | forge script, per-chain config, encrypted keystore, Etherscan verification |
| 10 · dApp front-end | viem clients, approve-then-act flow, live events |
| 11 · Capstone & ecosystem | Inspector as oracle with a buyer veto; no proxy; invariant tests |
| 12 · The EVM | Struct packing: one SSTORE instead of five |

## Award

BinaKey took 1st place at the course Demo Day, organized by HIGGS and TSU KTIC.

<img src="docs/certificate.webp" alt="Certificate awarded to Otar Kantidze: the project took 1st place" width="640">

## License

[MIT](LICENSE) © 2026 Otar Kantidze
