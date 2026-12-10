import { cn } from "@/lib/utils";
import type { Badge as BadgeKey, StageKey } from "@/lib/view";

// Line icons of SPEC-design/desk.dc.html: the six stages, the two filters and the two links.
const LINES: Record<StageKey | "needs" | "running" | "recurring" | "settings", string> = {
  agent: "M7 8h10a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2zM12 8V5M12 3v.1M9.5 12.5v1.5M14.5 12.5v1.5M3 12.5v2M21 12.5v2",
  review: "M5 4h14a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-9l-5 4v-4a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM8 8.5h8M8 12h5",
  verify: "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18zM12 7.5a4.5 4.5 0 1 0 0 9a4.5 4.5 0 1 0 0-9zM12 11.5v1",
  checks: "M4 6l1.5 1.5L8 5M4 12l1.5 1.5L8 11M4 18l1.5 1.5L8 17M11 6.5h9M11 12.5h9M11 18.5h9",
  pr: "M12 15V3M7.5 7.5L12 3l4.5 4.5M4 14v5a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-5",
  merge: "M6 3a2 2 0 1 0 0 4a2 2 0 1 0 0-4M6 7v14M18 13a2 2 0 1 0 0 4a2 2 0 1 0 0-4M6 9c0 4 4 6 10 6",
  needs: "M4 13l2.5-8h11L20 13v6H4zM4 13h5l1 2h4l1-2h5",
  running: "M8 5l11 7l-11 7z",
  recurring: "M17 2l3 3l-3 3M4 11V9a4 4 0 0 1 4-4h12M7 22l-3-3l3-3M20 13v2a4 4 0 0 1-4 4H4",
  settings: "M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M14 4v4M8 10v4M16 16v4",
};

/** A line icon in the text colour; hidden from screen readers. */
export function Line({ name, size = 16, width = 2, className }: { name: keyof typeof LINES; size?: number; width?: number; className?: string }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true" className={className}>
      <path d={LINES[name]} fill="none" stroke="currentColor" strokeWidth={width} strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

// Each state has its own shape and no colour. Fields: [disc, ring dash, mark path, mark, word]. Use classes, not var(), because Tailwind emits only the colours a class uses.
const BADGES: Record<BadgeKey, [string, string, string, string, string]> = {
  done: ["fill-on-ink stroke-on-ink", "none", "M7.5 12.5l3 3l6-6.5", "stroke-ink", "done"],
  run: ["fill-white stroke-ink", "none", "M10 8.5l5 3.5l-5 3.5z", "stroke-ink", "running"],
  fail: ["fill-ink stroke-ink", "none", "M9 9l6 6M15 9l-6 6", "stroke-white", "failed"],
  ask: ["fill-ink stroke-ink", "none", "M9.6 9.6a2.5 2.5 0 1 1 3.4 2.3c-.6.3-1 .8-1 1.6M12 16.8v.1", "stroke-white", "waits for you"],
  wait: ["fill-white stroke-muted", "none", "M12 7.5V12l3 2", "stroke-muted", "queued"],
  todo: ["fill-white stroke-line-strong", "none", "", "", "to do"],
  skip: ["fill-none stroke-line-strong", "2 2.6", "", "", "not in this job"],
};

export const badgeWord = (b: BadgeKey) => BADGES[b][4];

/** A state badge. Screen readers read it as an image with the state word as its name. The running badge pulses. */
export function Badge({ state, size = 16, className }: { state: BadgeKey; size?: number; className?: string }) {
  const [disc, dash, path, mark, word] = BADGES[state];
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" role="img" aria-label={word} className={cn("flex-none", state === "run" && "animate-pulse-dot", className)}>
      <circle cx="12" cy="12" r="10" className={disc} strokeWidth={1.5} strokeDasharray={dash} />
      {path && <path d={path} fill="none" className={mark} strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round" />}
    </svg>
  );
}
