import { AnimatePresence, motion } from "motion/react";
import type { Project } from "../useProject";

// Isometric helpers. Base front corner at (cx, yb); `a` = right face width, `b` = left face width.
const cx = 250;
const a = 118;
const b = 96;
const R = (u: number, v: number, yb: number) => `${cx + a * u},${yb - (a * u) / 2 - v}`;
const L = (u: number, v: number, yb: number) => `${cx - b * u},${yb - (b * u) / 2 - v}`;
const quad = (f: typeof R, u0: number, u1: number, v0: number, v1: number, yb: number) =>
  [f(u0, v0, yb), f(u1, v0, yb), f(u1, v1, yb), f(u0, v1, yb)].join(" ");

const GROUND = 430;
const HEIGHTS = [44, 84, 84, 56];

type Look = "built" | "review" | "plan" | "ruin";

function Block({ i, look }: { i: number; look: Look }) {
  const yb = GROUND - HEIGHTS.slice(0, i).reduce((s, x) => s + x, 0);
  const h = HEIGHTS[i];
  const left = quad(L, 0, 1, 0, h, yb);
  const right = quad(R, 0, 1, 0, h, yb);
  const top = [R(0, h, yb), R(1, h, yb), `${cx + a - b},${yb - a / 2 - b / 2 - h}`, L(1, h, yb)].join(" ");

  if (look === "plan" || look === "review") {
    const review = look === "review";
    const stroke = review ? "var(--cream)" : "rgba(243,236,230,.16)";
    return (
      <g>
        {[left, right, top].map((p, k) => (
          <motion.polygon
            key={k}
            points={p}
            fill={review ? "rgba(208,96,63,.10)" : "none"}
            stroke={stroke}
            strokeWidth={review ? 1.6 : 1}
            strokeDasharray="6 6"
            animate={review ? { strokeDashoffset: [0, -24] } : undefined}
            transition={review ? { duration: 1.2, repeat: Infinity, ease: "linear" } : undefined}
          />
        ))}
        {review &&
          [0.15, 0.5, 0.85].map((u) => (
            <motion.line
              key={u}
              x1={cx + a * u + 6}
              x2={cx + a * u + 6}
              y1={yb - (a * u) / 2 + 2}
              y2={yb - (a * u) / 2 - h - 10}
              stroke="var(--cream)"
              strokeOpacity={0.5}
              strokeWidth={1.2}
              initial={{ pathLength: 0 }}
              animate={{ pathLength: 1 }}
              transition={{ duration: 0.8, delay: u }}
            />
          ))}
      </g>
    );
  }

  const ruin = look === "ruin";
  const fillL = ruin ? "#34312f" : "#2b2421";
  const fillR = ruin ? "#5c5753" : "var(--brick)";
  const fillT = ruin ? "#6b6561" : "#dd7150";
  const winR = ruin ? "#3f3b38" : "#8e3a25";
  const winL = ruin ? "#272523" : "#1a1513";
  const rows = i === 0 ? [] : i === 3 ? [0.3] : [0.22, 0.62];

  return (
    <motion.g
      initial={{ y: -70, opacity: 0 }}
      animate={{ y: 0, opacity: 1, rotate: ruin ? (i % 2 ? 0.8 : -0.6) : 0 }}
      transition={{ type: "spring", stiffness: 170, damping: 15 }}
      style={{ transformOrigin: `${cx}px ${yb}px` }}
    >
      <polygon points={left} fill={fillL} />
      <polygon points={right} fill={fillR} style={{ transition: "fill .8s" }} />
      <polygon points={top} fill={fillT} style={{ transition: "fill .8s" }} />
      {/* light edge on the corner facing the light */}
      <line x1={cx} y1={yb} x2={cx} y2={yb - h} stroke="#f2b39c" strokeOpacity={ruin ? 0.15 : 0.55} strokeWidth={1.2} />
      {rows.map((v) =>
        [0.12, 0.42, 0.72].map((u) => (
          <g key={`${v}-${u}`}>
            <polygon points={quad(R, u, u + 0.18, h * v, h * v + h * 0.26, yb)} fill={winR} />
            <polygon points={quad(L, u, u + 0.18, h * v, h * v + h * 0.26, yb)} fill={winL} />
          </g>
        )),
      )}
      {i === 0 && (
        // the entrance door, on the right face
        <polygon points={quad(R, 0.4, 0.58, 0, 30, yb)} fill={ruin ? "#2f2c2a" : "#3a1c12"} />
      )}
      {ruin && i > 0 && (
        <path
          d={`M${cx + a * 0.3} ${yb - a * 0.15 - h * 0.1} l10 -18 -8 -10 12 -20`}
          stroke="#1b1918"
          strokeWidth={2}
          fill="none"
        />
      )}
    </motion.g>
  );
}

function Crane({ active, hookY }: { active: boolean; hookY: number }) {
  const mx = 448;
  return (
    <motion.g animate={{ opacity: active ? 1 : 0.25 }} transition={{ duration: 0.8 }}>
      <line x1={mx} y1={GROUND - 30} x2={mx} y2={88} stroke="#6f625a" strokeWidth={3} />
      <line x1={mx + 10} y1={GROUND - 34} x2={mx + 10} y2={92} stroke="#6f625a" strokeWidth={3} />
      {Array.from({ length: 15 }, (_, k) => (
        <line key={k} x1={mx} y1={GROUND - 34 - k * 22} x2={mx + 10} y2={GROUND - 56 - k * 22} stroke="#6f625a" strokeWidth={1.2} />
      ))}
      <line x1={250} y1={92} x2={500} y2={92} stroke="#8a7a70" strokeWidth={4} />
      <line x1={mx + 5} y1={60} x2={260} y2={92} stroke="#6f625a" strokeWidth={1.2} />
      <line x1={mx + 5} y1={60} x2={500} y2={92} stroke="#6f625a" strokeWidth={1.2} />
      <rect x={470} y={92} width={26} height={16} fill="#4a403b" />
      <motion.g animate={{ y: active ? [0, 14, 0] : 0 }} transition={{ duration: 3.2, repeat: active ? Infinity : 0, ease: "easeInOut" }}>
        <line x1={318} y1={92} x2={318} y2={hookY} stroke="#a89a90" strokeWidth={1.2} />
        <path d={`M313 ${hookY} h10 v6 a5 5 0 1 1 -10 0`} fill="none" stroke="var(--brick)" strokeWidth={2.4} />
      </motion.g>
    </motion.g>
  );
}

/// The picture: the building grows one block per released stage.
export function Building({ project }: { project?: Project }) {
  const state = project?.state ?? 0;
  const failed = state === 3;
  const done = state === 2;
  const looks: Look[] = [0, 1, 2, 3].map((i) => {
    const s = project?.stages[i];
    if (!s) return "plan";
    if (s.status === 2) return failed ? "ruin" : "built";
    if (s.status === 1 && !failed) return "review";
    return "plan";
  });
  const builtHeight = looks.reduce((h, l, i) => (l === "built" || l === "ruin" ? h + HEIGHTS[i] : h), 0);

  return (
    <svg viewBox="0 0 520 470" className="building" role="img" aria-label="Building progress">
      {/* distant blocks of the city */}
      <g fill="#1d1816">
        <rect x={18} y={300} width={46} height={130} />
        <rect x={70} y={262} width={34} height={168} />
        <rect x={110} y={320} width={40} height={110} />
        <rect x={392} y={340} width={30} height={90} />
      </g>
      {/* ground plot and shadow */}
      <polygon
        points={`${cx},${GROUND + 22} ${cx + a + 34},${GROUND - a / 2 + 5} ${cx + a - b},${GROUND - a / 2 - b / 2 - 12} ${cx - b - 34},${GROUND - b / 2 + 5}`}
        fill="#1e1815"
        stroke="#2c2420"
      />
      <motion.polygon
        animate={{ opacity: builtHeight ? 0.5 : 0 }}
        points={`${cx},${GROUND} ${cx + a},${GROUND - a / 2} ${cx + a + 70},${GROUND - a / 2 + 18} ${cx + 70},${GROUND + 18}`}
        fill="#000"
      />
      <Crane active={!failed && !done} hookY={GROUND - builtHeight - 70 < 120 ? 120 : GROUND - builtHeight - 70} />
      <AnimatePresence>
        {looks.map((look, i) => (
          <Block key={`${i}-${look}`} i={i} look={look} />
        ))}
      </AnimatePresence>
      {done && (
        <motion.g
          initial={{ x: -120, opacity: 0 }}
          animate={{ x: 0, opacity: 1 }}
          transition={{ type: "spring", stiffness: 90, damping: 14, delay: 0.6 }}
        >
          <path
            d={`M${cx + 40} ${GROUND - 20} l8 -8 h12 l8 8 -8 8 h-12z M${cx + 66} ${GROUND - 22} h44 l5 4 -5 4 h-4 l-3 -3 -3 3 h-4 l-3 -3 -3 3 h-24z`}
            fill="#f6d2c3"
            stroke="#14100e"
            strokeWidth={1.5}
          />
        </motion.g>
      )}
      {failed && (
        <motion.text
          x={cx}
          y={150}
          textAnchor="middle"
          className="stamp"
          initial={{ scale: 1.6, opacity: 0, rotate: -8 }}
          animate={{ scale: 1, opacity: 1, rotate: -8 }}
          transition={{ type: "spring", stiffness: 200, damping: 12 }}
        >
          DEADLINE MISSED · REFUNDS OPEN
        </motion.text>
      )}
    </svg>
  );
}
