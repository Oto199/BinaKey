import { motion } from "motion/react";
import { zeroAddress, type Abi, type Address } from "viem";
import { escrowAbi, tokenAbi } from "../abi";
import { money } from "../chain";
import { ESCROW, nameOf, PEOPLE, UNITS } from "../config";
import { useNow, type Project } from "../useProject";
import { useTx, type Call } from "./Tx";

/// The four apartments. A free one can be reserved: approve, then reserve
/// (Lesson 8 step 3: approve + safeTransferFrom; Lesson 10: the two-transaction flow).
export function Units({ project, account }: { project?: Project; account?: Address }) {
  const { run, busy } = useTx();
  const now = useNow();
  if (!project) return <div className="units skeleton" />;
  const role = account ? PEOPLE[account.toLowerCase()]?.role : undefined;
  const open = project.state === 0 && now <= project.salesDeadline;

  const reserve = (id: number, price: bigint) => {
    if (!account) return;
    const calls: Call[] = [];
    if ((project.me?.allowance ?? 0n) < price) {
      calls.push({ label: "1/2 Approve tGEL", address: project.token, abi: tokenAbi as Abi, functionName: "approve", args: [ESCROW, price] });
    }
    calls.push({
      label: calls.length ? "2/2 Reserve" : "Reserve",
      address: ESCROW,
      abi: escrowAbi as Abi,
      functionName: "reserve",
      args: [BigInt(id)],
    });
    run(`Reserve ${UNITS[id]?.label ?? `Apt ${id + 1}`}`, account, calls);
  };

  return (
    <div className="units">
      {project.units.map((u, i) => {
        const sold = u.buyer !== zeroAddress;
        const mine = sold && account && u.buyer.toLowerCase() === account.toLowerCase();
        const canBuy = open && !sold && !!account && role !== "developer" && role !== "inspector";
        const poor = canBuy && (project.me?.balance ?? 0n) < u.price;
        return (
          <motion.article
            key={u.id}
            className={`unit ${sold ? "sold" : ""} ${mine ? "mine" : ""}`}
            layout
            initial={{ opacity: 0, y: 20 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ delay: 0.05 * i, type: "spring", stiffness: 200, damping: 22 }}
            whileHover={{ y: -4 }}
          >
            <header>
              <b>{UNITS[i]?.label ?? `Apt ${i + 1}`}</b>
              <span>{UNITS[i]?.detail}</span>
            </header>
            <strong className="price">
              {money(u.price, project.decimals)} <small>{project.symbol}</small>
            </strong>
            {sold ? (
              <motion.div className="owner" initial={{ scale: 1.4, opacity: 0, rotate: -6 }} animate={{ scale: 1, opacity: 1, rotate: -3 }}>
                Reserved by <b>{mine ? "you" : nameOf(u.buyer)}</b>
              </motion.div>
            ) : (
              <motion.button
                className="btn"
                disabled={!canBuy || poor || busy}
                whileTap={{ scale: 0.96 }}
                onClick={() => reserve(u.id, u.price)}
                title={!account ? "Connect a wallet" : poor ? "Get tGEL from the faucet first" : undefined}
              >
                {!open ? "Sale closed" : !account ? "Connect to reserve" : poor ? "Need tGEL" : "Reserve"}
              </motion.button>
            )}
          </motion.article>
        );
      })}
      <p className="note">Apartment sizes are sample listing details; prices, buyers and money are live on Sepolia.</p>
    </div>
  );
}
