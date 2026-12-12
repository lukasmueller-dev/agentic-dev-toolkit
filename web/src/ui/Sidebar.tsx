import type { ReactNode } from "react";
import { cn } from "./cn";

/** The list column, 280 px on bg-soft: HEAD, a mono upper-case LABEL, the FILTER, the list, a FOOTER line. FULL: the width of a PhonePage on bg-ground. `-mx-2` puts a row's text at the page's 20 px edge; the filter and the footer start at that edge too. */
export function Sidebar(props: { ariaLabel: string; label?: string; head?: ReactNode; filter?: ReactNode; footer?: ReactNode; full?: boolean; children: ReactNode }) {
  return (
    <nav
      aria-label={props.ariaLabel}
      // full: -mx-2 puts a row's 8 px padding outside the page's 20 px edge; px-2 and mx-2 start the filter and the footer at that edge.
      className={cn("box-border flex flex-col gap-3", props.full ? "-mx-2 flex-1 bg-ground pb-5" : "w-[280px] flex-none overflow-y-auto border-r border-line bg-soft px-3 pt-4")}
    >
      {props.head}
      {props.label && <span className="px-2 font-mono text-label font-semibold text-muted uppercase">{props.label}</span>}
      {props.filter && <div className={cn(props.full && "px-2")}>{props.filter}</div>}
      <div className="flex flex-col gap-3">{props.children}</div>
      {props.footer && <span className={cn("mt-auto border-t border-line pt-2.5 pb-3 text-[12px] leading-[18px] text-muted tabular-nums", props.full ? "mx-2" : "px-2")}>{props.footer}</span>}
    </nav>
  );
}
