import { motion } from "motion/react";

const LESSONS = [
  ["1", "Hashes, signatures, Sybil", "Inspection report stored as its keccak256 fingerprint. Votes weighted by money, so empty wallets have no say."],
  ["2", "Why Ethereum", "The refund works even if the developer, and we, disappear. Trust the code, not the operator."],
  ["3", "First contract in Remix", "Compile, deploy, call, read: the same cycle, now on Sepolia. The verified source opens in Remix straight from Etherscan."],
  ["4", "Foundry", "forge for build and tests, anvil for local runs, cast to read the chain live."],
  ["5", "Solidity deep dive", "enum state machine, custom errors with data, indexed events, modifiers, deadlines, good-samaritan calls."],
  ["6", "Testing", "53 tests: every happy path and every revert, expectEmit, mockCallRevert, a 1,000-run fuzz test."],
  ["7", "Security", "Checks-effects-interactions plus nonReentrant, pull over push, no loops over buyers. The Lesson 7 attacker fails."],
  ["8", "Token standards", "Payments in an ERC-20 via approve + safeTransferFrom. Soulbound ERC-721 reservation with a deterministic id and an ERC-165 check."],
  ["9", "Deployment", "forge script with per-chain config, encrypted keystore (no private key in .env), verified on Etherscan."],
  ["10", "dApp front-end", "This page: viem public and wallet clients, the approve-then-act flow, live events with watchContractEvent."],
  ["11", "Capstone & ecosystem", "The inspector is an oracle, so buyers get a veto. No proxy: rules can't change after people pay. Invariant tests."],
  ["12", "The EVM", "The five small Stage fields share one storage slot: one SSTORE instead of five."],
];

/// Every lesson, and where it lives in BinaKey.
export function CourseMap() {
  return (
    <ol className="course">
      {LESSONS.map(([n, topic, where], i) => (
        <motion.li
          key={n}
          initial={{ opacity: 0, y: 18 }}
          whileInView={{ opacity: 1, y: 0 }}
          viewport={{ once: true, margin: "-40px" }}
          transition={{ delay: (i % 4) * 0.06, type: "spring", stiffness: 160, damping: 20 }}
        >
          <span className="ln">{n}</span>
          <div>
            <b>{topic}</b>
            <p>{where}</p>
          </div>
        </motion.li>
      ))}
    </ol>
  );
}
