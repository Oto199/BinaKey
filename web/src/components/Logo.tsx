import { motion } from "motion/react";

/// The BinaKey mark, rebuilt as SVG: four brick courses (one per stage) and a key.
/// Courses drop in one by one on load; `filled` lights only the released stages.
export function Logo({ size = 40, filled = 4 }: { size?: number; filled?: number }) {
  const courses = [0, 1, 2, 3];
  const h = 11;
  const gap = 3;
  return (
    <svg width={size} height={size * 1.125} viewBox="0 0 64 72" aria-label="BinaKey" role="img">
      {courses.map((i) => {
        const t = 6 + i * (h + gap);
        const lit = 3 - i < filled; // bottom course = first stage
        return (
          <motion.g
            key={i}
            initial={{ y: -18, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            transition={{ type: "spring", stiffness: 260, damping: 18, delay: 0.08 * (3 - i) }}
          >
            <polygon points={`6,${t + 6} 32,${t} 32,${t + h} 6,${t + h + 6}`} fill={lit ? "#3b312c" : "#2a2320"} />
            <polygon
              points={`32,${t} 58,${t + 6} 58,${t + h + 6} 32,${t + h}`}
              fill={lit ? "var(--brick)" : "#4a2c22"}
              style={{ transition: "fill .6s" }}
            />
          </motion.g>
        );
      })}
      <motion.g
        initial={{ x: -26, opacity: 0 }}
        animate={{ x: 0, opacity: 1 }}
        transition={{ type: "spring", stiffness: 140, damping: 16, delay: 0.5 }}
      >
        {/* key, cut out in the background colour like the original mark */}
        <path
          d="M4 35.5 8 31h7l4 4.5L15 40H8z M18 34h28l3 2.5-3 2.5h-2l-1.5-1.5L41 39h-2l-1.5-1.5L36 39H18z"
          fill="var(--bg)"
        />
        <circle cx="11.5" cy="35.5" r="2" fill="#3b312c" />
      </motion.g>
    </svg>
  );
}
