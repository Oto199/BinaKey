#!/usr/bin/env bash
# Local backup demo on anvil (Lesson 4): deploys BinaKey and plays the story up to
# "foundation released, frame under review". Uses anvil's well-known TEST keys only.
#
#   anvil --chain-id 11155111 --host 0.0.0.0     # in another terminal
#   bash scripts/local-demo.sh
#   then open the web app with ?rpc=http://127.0.0.1:8545&escrow=<printed address>
set -euo pipefail
cd "$(dirname "$0")/.."
RPC=${RPC:-http://127.0.0.1:8545}

DEV_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
INSP_KEY=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
BUYER_KEYS=(
  0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a
  0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6
  0x47e179ec197488593b187f80a00eb0da91f1b9d0b13f8733639f19c30a34926a
)
DEV=$(cast wallet address $DEV_KEY)
INSP=$(cast wallet address $INSP_KEY)
NONCE=$(cast nonce $DEV --rpc-url $RPC)

INSPECTOR=$INSP SALES_MINUTES=15 REVIEW_MINUTES=3 STAGE_MINUTES=20 \
  forge script script/DeployBinaKey.s.sol --rpc-url $RPC --private-key $DEV_KEY --broadcast -q >/dev/null
TOKEN=$(cast compute-address $DEV --nonce $NONCE | awk '{print $NF}')
ESCROW=$(cast compute-address $DEV --nonce $((NONCE + 2)) | awk '{print $NF}')
send() { cast send -q --rpc-url $RPC --private-key "$@" >/dev/null; }
warp() { cast rpc -q --rpc-url $RPC evm_increaseTime $1 >/dev/null; cast rpc -q --rpc-url $RPC evm_mine >/dev/null; }

for i in 0 1 2; do
  k=${BUYER_KEYS[$i]}
  price=$(cast call $ESCROW "priceOf(uint256)(uint256)" $i --rpc-url $RPC | awk '{print $1}')
  send $k $TOKEN "faucet()"
  send $k $TOKEN "approve(address,uint256)" $ESCROW $price
  send $k $ESCROW "reserve(uint256)" $i
done
warp 1000
send $DEV_KEY $ESCROW "closeSales()"
send $INSP_KEY $ESCROW "approveStage(bytes32)" $(cast keccak "Foundation poured. 14 photos.")
warp 200
send $DEV_KEY $ESCROW "releaseStage()"
send $DEV_KEY $ESCROW "withdraw()"
send $INSP_KEY $ESCROW "approveStage(bytes32)" $(cast keccak "Frame report")

echo "TOKEN=$TOKEN"
echo "ESCROW=$ESCROW"
