import { cn } from "./cn";

/** The state marks, then the result shapes. */
export type MarkKind = "running" | "done" | "failed" | "needs-you" | "queued" | "todo" | "skipped" | "staged" | "check" | "cross" | "dash" | "diamond" | "square";

// A ring or disc per state: [classes, ring width, dash]. Use classes, not var(), because Tailwind writes only the colours that a class names.
const RINGS: Partial<Record<MarkKind, [string, number, string]>> = {
  running: ["fill-none stroke-ink", 3, "none"],
  done: ["fill-edge stroke-edge", 2, "none"],
  failed: ["fill-ink stroke-ink", 2, "none"],
  "needs-you": ["fill-ink stroke-ink", 2, "none"],
  queued: ["fill-none stroke-muted", 2, "none"],
  todo: ["fill-none stroke-line-strong", 2, "none"],
  skipped: ["fill-none stroke-line-strong", 2, "2 2.6"],
  staged: ["fill-none stroke-line-strong", 2, "2 2.6"],
};
const SHAPES: Partial<Record<MarkKind, string>> = {
  check: "M5 12.5l4.5 4.5L19 7.5",
  cross: "M6 6l12 12M18 6L6 18",
  dash: "M5 12h14",
  diamond: "M12 3l9 9-9 9-9-9z",
  square: "M5 5h14v14H5z",
};

/** A state mark or a result shape, 10 to 14 px, ink and grey only. The running ring pulses. TONE colours a result shape. LABEL names it for screen readers; with none it is hidden. */
export function Mark({ kind, label, size = 12, tone = "ink", className }: { kind: MarkKind; label?: string; size?: number; tone?: "ink" | "muted"; className?: string }) {
  const ring = RINGS[kind];
  const a11y = label ? { role: "img", "aria-label": label } : { "aria-hidden": true };
  const solid = kind === "diamond" || kind === "square";
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" {...a11y} className={cn("flex-none", kind === "running" && "animate-pulse-dot", className)}>
      {ring ? (
        <circle cx="12" cy="12" r={10 - ring[1] / 2} className={ring[0]} strokeWidth={ring[1]} strokeDasharray={ring[2]} />
      ) : (
        <path
          d={SHAPES[kind]}
          strokeWidth={3}
          strokeLinecap="round"
          strokeLinejoin="round"
          className={tone === "ink" ? (solid ? "fill-ink stroke-ink" : "fill-none stroke-ink") : solid ? "fill-muted stroke-muted" : "fill-none stroke-muted"}
        />
      )}
    </svg>
  );
}
