import type { ReactNode } from "react";

/** A mono line (OVER) 4 px above the title; the ACTIONS right of the first title line; a small muted SUB line under the title; then the BADGE and a mono FACTS line. On a phone the actions go under the title. */
export function EntityHeader(props: { over?: ReactNode; overTitle?: string; title: ReactNode; actions?: ReactNode; sub?: ReactNode; badge?: ReactNode; facts?: ReactNode }) {
  return (
    <div className="flex flex-col">
      {props.over && (
        <span title={props.overTitle} className="mb-1 self-start font-mono text-[12px] leading-4 text-muted">
          {props.over}
        </span>
      )}
      <div className="flex items-start gap-4 max-lg:flex-col max-lg:gap-2.5">
        <h1 tabIndex={-1} className="m-0 min-w-0 text-[26px] leading-8 font-semibold tracking-[-0.02em] [overflow-wrap:anywhere] outline-none lg:flex-1 max-lg:text-[22px] max-lg:leading-7">
          {props.title}
        </h1>
        {props.actions && <div className="flex flex-none flex-wrap items-center gap-2 lg:h-8">{props.actions}</div>}
      </div>
      {props.sub && <p className="m-0 mt-1 text-[13px] leading-5 text-muted">{props.sub}</p>}
      {(props.badge || props.facts) && (
        <div className="mt-2.5 flex flex-wrap items-center gap-x-3 gap-y-1">
          {props.badge}
          {props.facts && <span className="min-w-0 font-mono text-[12px] leading-4 [overflow-wrap:anywhere] text-muted">{props.facts}</span>}
        </div>
      )}
    </div>
  );
}
