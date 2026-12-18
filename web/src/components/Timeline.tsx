import { motion } from "motion/react";
import { STAGES } from "../config";
import { countdown, useNow, type Project } from "../useProject";

/// Sale + four stages, as steps. The live one pulses and counts down.
export function Timeline({ project }: { project?: Project }) {
  const now = useNow();
  if (!project) return <div className="timeline skeleton" />;
  const { state, stages, currentStage, salesDeadline, totalDeposits } = project;

  const steps = [
    {
      name: "Sale",
      ka: "გაყიდვა",
      share: "",
      status: state === 0 ? "live" : state === 3 && totalDeposits < project.goal && currentStage === 0 && stages[0].status === 0 ? "failed" : "done",
      note:
        state === 0
          ? salesDeadline > now
            ? `closes in ${countdown(salesDeadline - now)}`
            : "closed: anyone can settle it"
          : `${project.unitsSold} of ${project.units.length} sold`,
    },
    ...stages.map((s, i) => {
      let status = "todo";
      let note = s.deadline > now ? `deadline in ${countdown(s.deadline - now)}` : "deadline passed";
      if (s.status === 2) {
        status = "done";
        note = "released";
      } else if (state === 3 && i === currentStage) {
        status = "failed";
        note = "deadline missed";
      } else if (state === 1 && i === currentStage) {
        if (s.status === 1) {
          status = "review";
          note = s.reviewEnds > now ? `objections close in ${countdown(s.reviewEnds - now)}` : "ready to release";
        } else {
          status = "live";
          note = s.deadline > now ? `inspection due in ${countdown(s.deadline - now)}` : "deadline passed";
        }
      } else if (state === 3) {
        status = "off";
        note = "cancelled";
      }
      return { name: STAGES[i].name, ka: STAGES[i].ka, share: `${s.bps / 100}%`, status, note };
    }),
  ];
  const doneCount = steps.filter((s) => s.status === "done").length;

  return (
    <ol className="timeline">
      <motion.span
        className="tl-fill"
        initial={{ scaleY: 0 }}
        animate={{ scaleY: Math.max(doneCount - 0.5, 0) / (steps.length - 1) }}
        transition={{ type: "spring", stiffness: 50, damping: 16 }}
      />
      {steps.map((s, i) => (
        <motion.li
          key={s.name}
          className={`step ${s.status}`}
          initial={{ opacity: 0, x: 16 }}
          animate={{ opacity: 1, x: 0 }}
          transition={{ delay: 0.15 + i * 0.07 }}
        >
          <span className="dot">
            {(s.status === "live" || s.status === "review") && (
              <motion.span className="ping" animate={{ scale: [1, 2.4], opacity: [0.6, 0] }} transition={{ duration: 1.6, repeat: Infinity }} />
            )}
          </span>
          <div className="stepbody">
            <div className="stephead">
              <b>{s.name}</b>
              <span lang="ka">{s.ka}</span>
              {s.share && <em>{s.share}</em>}
            </div>
            <span className="stepnote">{s.note}</span>
          </div>
        </motion.li>
      ))}
    </ol>
  );
}
