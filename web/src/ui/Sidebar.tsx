import type { ReactNode } from "react";
import { cn } from "./cn";

/** The list column, 280 px on bg-soft: HEAD, a mono upper-case LABEL, the FILTER, the list, a FOOTER line. FULL: the full width, as a phone screen. */
export function Sidebar(props: { ariaLabel: string; label?: string; head?: ReactNode; filter?: ReactNode; footer?: ReactNode; full?: boolean; children: ReactNode }) {
  return (
    <nav
      aria-label={props.ariaLabel}
      className={cn("box-border flex flex-col gap-3 bg-soft", props.full ? "flex-1 px-3.5 pt-[18px] pb-5" : "w-[280px] flex-none overflow-y-auto border-r border-line px-3 pt-4")}
    >
      {props.head}
      {props.label && <span className="px-2 font-mono text-label font-semibold text-muted uppercase">{props.label}</span>}
      {props.filter}
      <div className="flex flex-col gap-3">{props.children}</div>
      {props.footer && <span className="mt-auto border-t border-line px-2 pt-2.5 pb-3 text-[12px] leading-[18px] text-muted tabular-nums">{props.footer}</span>}
    </nav>
  );
}
