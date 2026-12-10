import type { ReactNode } from "react";
import type { State } from "@/api";
import { Badge, Line } from "@/components/Icon";
import { cn } from "@/lib/utils";
import { deskRepos, filterCount, rowLine, summary, type DeskRow, type Filter } from "@/lib/view";

const FILTERS: [Filter, string, string][] = [
  ["running", "Running", "No job runs."],
  ["open", "Open", "No open job."],
  ["archived", "Archived", "No archived job."],
];
const LINKS = [
  ["recurring", "Recurring"],
  ["settings", "Settings"],
] as const;

/** A two-line job row: badge, title and state word, then the stage and the time. The shown job has a grey background. */
function JobRow({ row, current, onPick, sub }: { row: DeskRow; current: boolean; onPick: (id: string) => void; sub: string }) {
  return (
    <button
      type="button"
      data-job={row.job.id}
      onClick={() => onPick(row.job.id)}
      aria-current={current ? "page" : undefined}
      className={cn(
        "grid w-full cursor-pointer grid-cols-[14px_minmax(0,1fr)_auto] items-baseline gap-x-2.5 rounded-[6px] border-0 bg-transparent px-2 py-[7px] text-left text-ink hover:bg-hover max-lg:min-h-11 max-lg:rounded-[8px]",
        current && "bg-hover",
      )}
    >
      <Badge state={row.badge} size={14} className="translate-y-[2px] self-start" />
      <span className={cn("truncate", current && "font-semibold")}>{row.job.title}</span>
      <span className="text-[12px] text-muted">{row.word}</span>
      <span className="col-start-2 col-end-4 truncate text-[12px] leading-[18px] text-muted">{sub}</span>
    </button>
  );
}

/** The job list: Summary, the filters Running, Open and Archived, the repos with their job rows, the update time. On a phone it is the list screen, with a top row. */
export function Sidebar(props: { state: State; current: string | undefined; onPick: (id: string) => void; filter: Filter; onFilter: (f: Filter) => void; babysit?: ReactNode; updated: number; phone?: boolean }) {
  const { state, current, onPick, filter, onFilter: setFilter, phone = false } = props;
  const at = new Date(props.updated);
  const now = Date.now() / 1000;
  const repos = deskRepos(state, filter);
  return (
    <nav
      aria-label="Jobs by repo"
      className={cn(
        "box-border flex flex-col gap-4 bg-soft",
        phone ? "min-h-dvh px-3.5 pt-[18px] pb-5" : "w-[clamp(280px,22vw,440px)] flex-none overflow-y-auto border-r border-line px-3 pt-4 pb-6",
      )}
    >
      {phone && (
        <div className="flex items-center gap-2 px-1">
          <span className="text-[15px] font-bold">vibe queue</span>
          {state.paused && <span className="text-[12px] text-muted">Paused</span>}
          <span className="ml-auto">{props.babysit}</span>
          {LINKS.map(([key, name]) => (
            <a key={key} href={`#/${key}`} aria-label={name} className="grid size-11 flex-none place-items-center rounded-[8px] text-muted">
              <Line name={key} size={17} />
            </a>
          ))}
        </div>
      )}
      <section aria-label="Summary" className="flex flex-col px-2 text-[13px] leading-5 text-muted max-lg:px-1.5">
        {summary(state, now).map((l, i) => (
          <p key={i} className={cn("m-0", i === 0 && "text-ink")}>
            {l}
          </p>
        ))}
      </section>
      <div role="group" aria-label="Filter" className="flex gap-1 px-1 max-lg:gap-2">
        {FILTERS.map(([key, name]) => (
          <button
            key={key}
            type="button"
            aria-pressed={filter === key}
            onClick={() => setFilter(key)}
            className={cn(
              "box-border flex cursor-pointer items-center gap-1.5 rounded-[6px] border-0 bg-transparent px-2.5 py-1 text-muted hover:bg-hover hover:text-ink",
              "max-lg:min-h-11 max-lg:rounded-full max-lg:border max-lg:border-solid max-lg:border-line max-lg:bg-white max-lg:text-[13px]",
              filter === key && "bg-hover font-semibold text-ink max-lg:border-edge max-lg:bg-hover",
            )}
          >
            {name}
            <span className="text-[12px] font-normal">{filterCount(state, key)}</span>
          </button>
        ))}
      </div>
      <div className="flex flex-col gap-3">
        {repos.length === 0 && <p className="m-0 px-2 text-[13px] text-muted max-lg:px-1.5">{state.jobs.length ? FILTERS.find(([k]) => k === filter)![2] : "No job yet."}</p>}
        {repos.map((g) => (
          <section key={g.repo} aria-label={g.name} className="flex flex-col gap-px">
            <div className="flex items-baseline gap-2 px-2 py-[3px] max-lg:px-1.5" title={g.repo}>
              <h2 className="m-0 text-[14px] font-semibold">{g.name}</h2>
              <span className="text-[12px] text-muted">{g.rows.length}</span>
            </div>
            {filter !== "archived" && <span className="px-2 pb-1 text-[12px] leading-[18px] text-muted max-lg:px-1.5">Next merge: {g.next}</span>}
            {g.rows.map((r) => (
              <JobRow key={r.job.id} row={r} current={r.job.id === current} onPick={onPick} sub={rowLine(state, r.job, now)} />
            ))}
          </section>
        ))}
      </div>
      <span className="mt-auto px-2 text-[12px] leading-[18px] text-muted max-lg:px-1.5">
        Read-only · updated {String(at.getHours()).padStart(2, "0")}:{String(at.getMinutes()).padStart(2, "0")}
      </span>
    </nav>
  );
}
