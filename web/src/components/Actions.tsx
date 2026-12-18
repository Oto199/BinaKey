import { AnimatePresence, motion } from "motion/react";
import { useEffect, useState } from "react";
import { keccak256, toBytes, type Abi, type Address } from "viem";
import { escrowAbi, tokenAbi } from "../abi";
import { money } from "../chain";
import { ESCROW, PEOPLE, STAGES, type Role } from "../config";
import { countdown, useNow, type Project } from "../useProject";
import { useTx } from "./Tx";

type Tab = Role | "anyone";
const TABS: { id: Tab; label: string }[] = [
  { id: "buyer", label: "Buyer" },
  { id: "inspector", label: "Inspector" },
  { id: "developer", label: "Developer" },
  { id: "anyone", label: "Anyone" },
];

const Chip = ({ children }: { children: string }) => <span className="chip">{children}</span>;

/// Scrambles toward the new hash whenever the report text changes.
function LiveHash({ value }: { value: string }) {
  const [shown, setShown] = useState(value);
  useEffect(() => {
    let frame = 0;
    const hex = "0123456789abcdef";
    const id = setInterval(() => {
      frame++;
      setShown(
        value
          .split("")
          .map((c, i) => (i < 2 || i < frame * 5 ? c : hex[Math.floor(Math.random() * 16)]))
          .join(""),
      );
      if (frame * 5 >= value.length) clearInterval(id);
    }, 16);
    return () => clearInterval(id);
  }, [value]);
  return <code className="hash">{shown}</code>;
}

export function Actions({ project, account }: { project?: Project; account?: Address }) {
  const role = account ? PEOPLE[account.toLowerCase()]?.role : undefined;
  const [tab, setTab] = useState<Tab>(role ?? "buyer");
  useEffect(() => setTab(role ?? "buyer"), [role]);

  return (
    <section className="actions">
      <div className="tabs" role="tablist">
        {TABS.map((t) => (
          <button key={t.id} role="tab" aria-selected={tab === t.id} className="tab" onClick={() => setTab(t.id)}>
            {tab === t.id && <motion.span layoutId="tabpill" className="tabpill" transition={{ type: "spring", stiffness: 400, damping: 32 }} />}
            <span>{t.label}</span>
            {role === t.id && <i className="you">you</i>}
          </button>
        ))}
      </div>
      <AnimatePresence mode="wait">
        <motion.div
          key={tab}
          className="panel"
          initial={{ opacity: 0, y: 10 }}
          animate={{ opacity: 1, y: 0 }}
          exit={{ opacity: 0, y: -8 }}
          transition={{ duration: 0.2 }}
        >
          {!project ? (
            <p className="muted">Reading the building from Sepolia…</p>
          ) : tab === "buyer" ? (
            <BuyerPanel project={project} account={account} />
          ) : tab === "inspector" ? (
            <InspectorPanel project={project} account={account} />
          ) : tab === "developer" ? (
            <DeveloperPanel project={project} account={account} />
          ) : (
            <AnyonePanel project={project} account={account} />
          )}
        </motion.div>
      </AnimatePresence>
    </section>
  );
}

type P = { project: Project; account?: Address };
const E = (functionName: string, label: string, args?: readonly unknown[]) => ({ label, address: ESCROW, abi: escrowAbi as Abi, functionName, args });

function Need({ account, who }: { account?: Address; who: string }) {
  return <p className="muted">{account ? `Switch MetaMask to the ${who} account to act here.` : "Connect a wallet to act here."}</p>;
}

function BuyerPanel({ project, account }: P) {
  const { run, busy } = useTx();
  const now = useNow();
  const me = project.me;
  const s = project.stages[project.currentStage];
  const sym = project.symbol;
  const weight = me && project.totalDeposits > 0n ? Number((me.deposit * 10000n) / project.totalDeposits) / 100 : 0;
  const objectedPct = s && project.totalDeposits > 0n ? Number((s.objections * 10000n) / project.totalDeposits) / 100 : 0;
  const reviewOpen = project.state === 1 && s?.status === 1 && s.reviewEnds > now;

  return (
    <div className="stack">
      <div className="line">
        <div>
          <span className="k">Your test lari</span>
          <b>{me ? money(me.balance, project.decimals) : "—"} {sym}</b>
        </div>
        <motion.button
          className="btn ghost"
          disabled={!account || busy}
          whileTap={{ scale: 0.96 }}
          onClick={() => account && run("Faucet", account, [{ label: "Mint 250,000 tGEL", address: project.token, abi: tokenAbi as Abi, functionName: "faucet" }])}
        >
          Get test lari
        </motion.button>
      </div>
      <div className="line">
        <div>
          <span className="k">Your deposit</span>
          <b>{me ? money(me.deposit, project.decimals) : "—"} {sym}</b>
        </div>
        <div>
          <span className="k">Your vote weight</span>
          <b>{weight}%</b>
        </div>
      </div>

      {project.state === 0 && (
        <p className="hint">
          Pick an apartment below. MetaMask asks twice: <b>approve</b> the escrow to take the price, then <b>reserve</b>. <Chip>L8 approve + transferFrom</Chip>
        </p>
      )}

      {reviewOpen && (
        <div className="callout">
          <p>
            The inspector says <b>{STAGES[project.currentStage].name}</b> is done. Not true? Object before the window closes in{" "}
            <b>{countdown(s.reviewEnds - now)}</b>. Half of all deposits blocks the release.
          </p>
          <div className="meter">
            <motion.i animate={{ width: `${Math.min(objectedPct * 2, 100)}%` }} transition={{ type: "spring", stiffness: 80, damping: 16 }} />
            <span>{objectedPct}% objected · 50% needed</span>
          </div>
          <motion.button
            className="btn danger"
            disabled={!account || !me?.deposit || me.objected || busy}
            whileTap={{ scale: 0.96 }}
            onClick={() => account && run(`Object to ${STAGES[project.currentStage].name}`, account, [E("object", "Object")])}
          >
            {me?.objected ? "You objected" : "Object: it isn't built"}
          </motion.button>
          <Chip>L1 Sybil: weight = money, not wallets</Chip>
        </div>
      )}

      {project.state === 3 && (
        <div className="callout">
          <p>
            The developer missed a deadline. Every buyer takes back their share of what's still locked:{" "}
            <b>{money(project.refundPool, project.decimals)} {sym}</b> in total.
          </p>
          <motion.button
            className="btn"
            disabled={!account || !me?.deposit || me.refunded || busy}
            whileTap={{ scale: 0.96 }}
            onClick={() => account && run("Claim refund", account, [E("claimRefund", "Claim refund")])}
          >
            {me?.refunded ? "Refund taken" : me?.refund ? `Claim ${money(me.refund, project.decimals)} ${sym}` : "No deposit"}
          </motion.button>
          <Chip>L7 pull over push · nonReentrant</Chip>
        </div>
      )}

      {project.state === 1 && !reviewOpen && <p className="muted">Nothing to vote on right now. You'll get a window to object when the inspector approves a stage.</p>}
      {project.state === 2 && <p className="muted">All stages are done. Your reservation NFT is your proof of purchase.</p>}
    </div>
  );
}

function InspectorPanel({ project, account }: P) {
  const { run, busy } = useTx();
  const now = useNow();
  const [report, setReport] = useState("");
  const isMe = account?.toLowerCase() === project.inspector.toLowerCase();
  const s = project.stages[project.currentStage];
  const hash = keccak256(toBytes(report || " "));
  const canApprove = project.state === 1 && s?.status === 0 && s.deadline >= now;

  if (!isMe) return <Need account={account} who="Inspector" />;
  if (!canApprove)
    return (
      <p className="muted">
        {project.state !== 1
          ? "Inspections start once the sale closes and building begins."
          : s?.status === 1
            ? "Your approval is under review by the buyers."
            : "This stage's deadline has passed."}
      </p>
    );

  return (
    <div className="stack">
      <p>
        Inspect <b>{STAGES[project.currentStage].name}</b>. The report itself stays off-chain; only its fingerprint goes on-chain, so it can't be edited later.{" "}
        <Chip>L1 keccak256 · L11 oracle = untrusted input</Chip>
      </p>
      <label className="field">
        <span>Inspection report</span>
        <textarea
          id="report"
          rows={3}
          value={report}
          onChange={(e) => setReport(e.target.value)}
          placeholder={`${STAGES[project.currentStage].name} inspected on site. Photos: 14. Concrete grade checked.`}
        />
      </label>
      <div className="line">
        <span className="k">On-chain fingerprint</span>
        <LiveHash value={hash} />
      </div>
      <motion.button
        className="btn"
        disabled={!report.trim() || busy}
        whileTap={{ scale: 0.96 }}
        onClick={() => account && run(`Approve ${STAGES[project.currentStage].name}`, account, [E("approveStage", "Approve stage", [hash])])}
      >
        Approve {STAGES[project.currentStage].name}
      </motion.button>
    </div>
  );
}

function DeveloperPanel({ project, account }: P) {
  const { run, busy } = useTx();
  const isMe = account?.toLowerCase() === project.developer.toLowerCase();
  const available = project.released - project.withdrawn;
  if (!isMe) return <Need account={account} who="Developer" />;
  return (
    <div className="stack">
      <div className="line">
        <div>
          <span className="k">Earned so far</span>
          <b>{money(project.released, project.decimals)} {project.symbol}</b>
        </div>
        <div>
          <span className="k">Ready to withdraw</span>
          <b className="accent">{money(available, project.decimals)} {project.symbol}</b>
        </div>
      </div>
      <motion.button
        className="btn"
        disabled={available === 0n || busy}
        whileTap={{ scale: 0.96 }}
        onClick={() => account && run("Withdraw", account, [E("withdraw", "Withdraw")])}
      >
        Withdraw
      </motion.button>
      <p className="hint">
        Money only reaches you stage by stage, after inspection and no buyer majority against it. <Chip>L7 pull over push</Chip>
      </p>
    </div>
  );
}

function AnyonePanel({ project, account }: P) {
  const { run, busy } = useTx();
  const now = useNow();
  const s = project.stages[project.currentStage];
  const soldOut = project.unitsSold === project.units.length;
  const rows = [
    {
      title: "Close the sale",
      why:
        project.state !== 0
          ? "done"
          : now > project.salesDeadline || soldOut
            ? "ready"
            : `in ${countdown(project.salesDeadline - now)}`,
      ok: project.state === 0 && (now > project.salesDeadline || soldOut),
      call: E("closeSales", "Close sale"),
    },
    {
      title: `Release ${STAGES[project.currentStage]?.name ?? ""}`,
      why:
        project.state === 1 && s?.status === 1
          ? s.reviewEnds <= now
            ? "ready"
            : `in ${countdown(s.reviewEnds - now)}`
          : "needs an approved stage",
      ok: project.state === 1 && s?.status === 1 && s.reviewEnds <= now,
      call: E("releaseStage", "Release stage"),
    },
    {
      title: "Mark the project failed",
      why:
        project.state === 1 && s?.status === 0
          ? s.deadline < now
            ? "deadline missed"
            : `possible in ${countdown(s.deadline - now)}`
          : "only after a missed deadline",
      ok: project.state === 1 && s?.status === 0 && s.deadline < now,
      call: E("markFailed", "Mark failed"),
    },
  ];
  return (
    <div className="stack">
      <p className="hint">
        No admin. Anyone can push the project forward when the rules allow it, even a bot. <Chip>L5 good samaritan</Chip>
      </p>
      {rows.map((r) => (
        <div key={r.title} className="line">
          <div>
            <b>{r.title}</b>
            <span className="k">{r.why}</span>
          </div>
          <motion.button
            className="btn ghost"
            disabled={!account || !r.ok || busy}
            whileTap={{ scale: 0.96 }}
            onClick={() => account && run(r.title, account, [r.call])}
          >
            Run
          </motion.button>
        </div>
      ))}
    </div>
  );
}
