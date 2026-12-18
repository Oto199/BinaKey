import { animate, motion, useMotionValue, useTransform } from "motion/react";
import { useEffect } from "react";
import { formatUnits } from "viem";
import type { Project } from "../useProject";

function Count({ value }: { value: number }) {
  const mv = useMotionValue(0);
  const text = useTransform(mv, (v) => Math.round(v).toLocaleString("en-US"));
  useEffect(() => {
    const c = animate(mv, value, { duration: 1.1, ease: [0.16, 1, 0.3, 1] });
    return () => c.stop();
  }, [value, mv]);
  return <motion.span>{text}</motion.span>;
}

/// Key figures: where every lari sits right now.
export function Figures({ project }: { project?: Project }) {
  const d = project?.decimals ?? 18;
  const n = (v?: bigint) => (v === undefined ? 0 : Number(formatUnits(v, d)));
  const total = n(project?.totalDeposits);
  const released = n(project?.released);
  const refunded = n(project?.refundedTotal);
  const locked = Math.max(total - released - refunded, 0);
  const goal = n(project?.goal);
  const items = [
    { label: "Paid in by buyers", value: total, sub: goal ? `goal ${goal.toLocaleString("en-US")}` : "" },
    { label: "Released to developer", value: released, sub: total ? `${Math.round((released / total) * 100)}% of deposits` : "" },
    { label: "Locked for buyers", value: locked, sub: refunded ? `${refunded.toLocaleString("en-US")} refunded` : "safe in the contract", accent: true },
  ];
  const pct = (x: number) => (total ? `${(x / total) * 100}%` : "0%");

  return (
    <div className="figures">
      <div className="figrow">
        {items.map((it) => (
          <div key={it.label} className={it.accent ? "fig accent" : "fig"}>
            <span className="figlabel">
              {it.label}, {project?.symbol ?? "tGEL"}
            </span>
            <strong>
              <Count value={it.value} />
            </strong>
            <span className="figsub">{it.sub}</span>
          </div>
        ))}
      </div>
      <div className="split" aria-hidden>
        <motion.i className="s-rel" animate={{ width: pct(released) }} transition={{ type: "spring", stiffness: 60, damping: 18 }} />
        <motion.i className="s-ref" animate={{ width: pct(refunded) }} transition={{ type: "spring", stiffness: 60, damping: 18 }} />
        <motion.i className="s-lock" animate={{ width: pct(locked) }} transition={{ type: "spring", stiffness: 60, damping: 18 }} />
      </div>
    </div>
  );
}
