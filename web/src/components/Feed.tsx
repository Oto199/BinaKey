import { AnimatePresence, motion } from "motion/react";
import { money } from "../chain";
import { EXPLORER, nameOf, STAGES, UNITS } from "../config";
import { useNow, type Activity, type Project } from "../useProject";

const KIND: Record<string, string> = {
  Reserved: "buy",
  BuildingStarted: "go",
  StageApproved: "check",
  Objected: "warn",
  StageRejected: "warn",
  StageReleased: "go",
  ProjectCompleted: "go",
  Withdrawn: "pay",
  ProjectFailed: "fail",
  Refunded: "pay",
};

function sentence(a: Activity, p?: Project) {
  const m = (v: bigint) => `${money(v, p?.decimals ?? 18)} ${p?.symbol ?? "tGEL"}`;
  const stage = (i: bigint) => STAGES[Number(i)]?.name ?? `Stage ${Number(i) + 1}`;
  const x = a.args;
  switch (a.name) {
    case "Reserved":
      return <><b>{nameOf(x.buyer)}</b> reserved {UNITS[Number(x.unitId)]?.label ?? `Apt ${Number(x.unitId) + 1}`} for {m(x.price)}</>;
    case "BuildingStarted":
      return <>Sale closed. Building starts with <b>{m(x.totalDeposits)}</b> in escrow</>;
    case "StageApproved":
      return <>Inspector approved <b>{stage(x.stage)}</b> · report <code>{String(x.reportHash).slice(0, 10)}…</code></>;
    case "Objected":
      return <><b>{nameOf(x.buyer)}</b> objected to {stage(x.stage)}</>;
    case "StageRejected":
      return <>Buyers <b>blocked</b> {stage(x.stage)}. The money stays locked</>;
    case "StageReleased":
      return <><b>{stage(x.stage)}</b> released: {m(x.amount)} to the developer</>;
    case "ProjectCompleted":
      return <>Every stage released. <b>Keys handed over</b></>;
    case "Withdrawn":
      return <>Developer withdrew {m(x.amount)}</>;
    case "ProjectFailed":
      return <>Deadline missed. <b>{m(x.refundPool)}</b> goes back to buyers</>;
    case "Refunded":
      return <><b>{nameOf(x.buyer)}</b> took back {m(x.amount)}</>;
    default:
      return a.name;
  }
}

function ago(now: number, t?: number) {
  if (!t) return "";
  const s = now - t;
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return `${Math.floor(s / 3600)} h ago`;
  return `${Math.floor(s / 86400)} d ago`;
}

/// The site log: every contract event, live (Lesson 10 watchContractEvent).
export function Feed({ activity, project }: { activity: Activity[]; project?: Project }) {
  const now = useNow();
  return (
    <div className="feed">
      {activity.length === 0 && <p className="muted">No events yet. The first reservation will appear here the moment its block lands.</p>}
      <ul>
        <AnimatePresence initial={false}>
          {activity.map((a) => (
            <motion.li
              key={a.key}
              layout
              initial={{ opacity: 0, x: -24, backgroundColor: "rgba(208,96,63,.22)" }}
              animate={{ opacity: 1, x: 0, backgroundColor: "rgba(208,96,63,0)" }}
              transition={{ type: "spring", stiffness: 260, damping: 26, backgroundColor: { duration: 2.4 } }}
              className={`ev ${KIND[a.name] ?? ""}`}
            >
              <i className="evdot" />
              <span className="evtext">{sentence(a, project)}</span>
              <a href={`${EXPLORER}/tx/${a.tx}`} target="_blank" rel="noreferrer" className="evtime">
                {ago(now, a.time) || `block ${a.block}`} ↗
              </a>
            </motion.li>
          ))}
        </AnimatePresence>
      </ul>
    </div>
  );
}
