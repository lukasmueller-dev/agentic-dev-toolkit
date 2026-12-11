import { cn } from "@/lib/utils";
import type { Badge as BadgeKey } from "@/lib/view";

const CHECKLIST = "M4 6l1.5 1.5L8 5M4 12l1.5 1.5L8 11M4 18l1.5 1.5L8 17M11 6.5h9M11 12.5h9M11 18.5h9";

// Line icons of the page: the stage boxes (Agent, First checks, one per skill, Final checks, PR, Merge) and the phone's two links.
const LINES = {
  agent: "M7 8h10a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2zM12 8V5M12 3v.1M9.5 12.5v1.5M14.5 12.5v1.5M3 12.5v2M21 12.5v2",
  code: "M5 4h14a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-9l-5 4v-4a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM8 8.5h8M8 12h5",
  unslop: "M4 6h16M4 11h10M4 16h6M14 14l6 6M20 14l-6 6",
  "blast-radius": "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18zM12 7.5a4.5 4.5 0 1 0 0 9a4.5 4.5 0 1 0 0-9zM12 11.5v1",
  app: "M4 4h16a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM3 8.5h18M8.5 14l2.5 2.5l4.5-4.5",
  "first-checks": CHECKLIST,
  checks: CHECKLIST,
  pr: "M12 15V3M7.5 7.5L12 3l4.5 4.5M4 14v5a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-5",
  merge: "M6 3a2 2 0 1 0 0 4a2 2 0 1 0 0-4M6 7v14M18 13a2 2 0 1 0 0 4a2 2 0 1 0 0-4M6 9c0 4 4 6 10 6",
  recurring: "M17 2l3 3l-3 3M4 11V9a4 4 0 0 1 4-4h12M7 22l-3-3l3-3M20 13v2a4 4 0 0 1-4 4H4",
  settings: "M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M14 4v4M8 10v4M16 16v4",
};

/** A line icon in the text colour; hidden from screen readers. A skill with no icon of its own gets the `code` icon. */
export function Line({ name, size = 16, width = 2, className }: { name: string; size?: number; width?: number; className?: string }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true" className={className}>
      <path d={LINES[name as keyof typeof LINES] ?? LINES.code} fill="none" stroke="currentColor" strokeWidth={width} strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

// A plain dot per state, no mark. Fields: [classes, ring width, ring dash, word]. Use classes, not var(), because Tailwind emits only the colours a class uses.
const BADGES: Record<BadgeKey, [string, number, string, string]> = {
  done: ["fill-edge stroke-edge", 1.5, "none", "done"],
  run: ["fill-none stroke-ink", 3, "none", "running"],
  fail: ["fill-ink stroke-ink", 1.5, "none", "failed"],
  ask: ["fill-ink stroke-ink", 1.5, "none", "waits for you"],
  wait: ["fill-none stroke-muted", 1.5, "none", "queued"],
  todo: ["fill-none stroke-line-strong", 1.5, "none", "to do"],
  skip: ["fill-none stroke-line-strong", 1.5, "2 2.6", "not in this job"],
};

export const badgeWord = (b: BadgeKey) => BADGES[b][3];

/** A state dot. Screen readers read it as an image with the state word as its name. The running ring pulses. */
export function Badge({ state, size = 16, className }: { state: BadgeKey; size?: number; className?: string }) {
  const [tone, width, dash, word] = BADGES[state];
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" role="img" aria-label={word} className={cn("flex-none", state === "run" && "animate-pulse-dot", className)}>
      <circle cx="12" cy="12" r={10 - width / 2} className={tone} strokeWidth={width} strokeDasharray={dash} />
    </svg>
  );
}
