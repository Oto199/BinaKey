#!/usr/bin/env bash
# Deploy a fresh demo building on Sepolia, reusing the existing tGEL token and NFT.
# Run inside the codespace; forge asks for the `deployer` keystore password.
#   bash scripts/deploy-demo.sh [salesMin] [reviewMin] [stageMin]
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PATH:$HOME/.foundry/bin"
set -a; source .env; set +a
export TOKEN=0x689fF140ad036D73c06150A3530F22c851ca8EE7
export NFT=0xC97e9F97A2aDfa3eF0714D8F53CC7B85462f11b7
export SALES_MINUTES_11155111=${1:-10} REVIEW_MINUTES_11155111=${2:-3} STAGE_MINUTES_11155111=${3:-15}
echo "Sale ${SALES_MINUTES_11155111} min, review ${REVIEW_MINUTES_11155111} min, stages every ${STAGE_MINUTES_11155111} min"
forge script script/DeployBinaKey.s.sol --rpc-url "$SEPOLIA_RPC_URL" --account deployer --broadcast --verify
ESCROW=$(jq -r '[.transactions[] | select(.contractName=="ApartmentEscrow")][0].contractAddress' broadcast/DeployBinaKey.s.sol/11155111/run-latest.json)
echo
echo "New building: $ESCROW"
echo "Open: https://oto199.github.io/BinaKey/?escrow=$ESCROW"
