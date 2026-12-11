import type { ComponentProps } from "react";
import { cn } from "./cn";

export type BadgeKind = "running" | "done" | "queued" | "staged" | "failed" | "needs-you";

const TONE: Record<BadgeKind, string> = {
  running: "border-ink text-ink",
  done: "border-line-strong text-muted",
  queued: "border-dashed border-edge text-muted",
  staged: "border-dashed border-edge text-muted",
  failed: "border-ink bg-ink text-ground",
  "needs-you": "border-ink bg-ink text-ground",
};

/** An outlined state word, mono upper case: ink while it runs, grey when done, dashed while it waits, filled ink when it failed or needs you. */
export function Badge({ kind, className, ...props }: { kind: BadgeKind } & ComponentProps<"span">) {
  return <span {...props} className={cn("box-border inline-flex h-[22px] flex-none items-center rounded-sm border px-1.5 font-mono text-label font-semibold uppercase", TONE[kind], className)} />;
}
