import type { ReactNode } from "react";
import type { State } from "@/api";
import { Badge, Line } from "@/components/Icon";
import { cn } from "@/lib/utils";
import { Summary } from "@/components/Summary";
import { deskRepos, filterCount, rowLine, type DeskRow, type Filter } from "@/lib/view";

const FILTERS: [Filter, string, string][] = [
  ["running", "Running", "No job runs."],
  ["open", "Open", "No open job."],
  ["archived", "Archived", "No archived job."],
];
const LINKS = [
  ["recurring", "Recurring"],
  ["settings", "Settings"],
] as const;

/** A two-line job row: badge, title and state word, then the stage name and the time. The shown job is a white card. */
function JobRow({ row, current, onPick, sub }: { row: DeskRow; current: boolean; onPick: (id: string) => void; sub: string }) {
  return (
    <button
      type="button"
      data-job={row.job.id}
      onClick={() => onPick(row.job.id)}
      aria-current={current ? "page" : undefined}
      className={cn(
        "box-border grid w-full cursor-pointer grid-cols-[14px_minmax(0,1fr)_auto] items-center gap-x-2.5 rounded-[8px] border border-transparent bg-transparent px-2 py-[7px] text-left text-ink max-lg:min-h-11",
        current ? "border-line bg-white shadow-card" : "hover:bg-hover",
      )}
    >
      <Badge state={row.badge} size={14} />
      <span className={cn("truncate leading-5", current && "font-semibold")}>{row.job.title}</span>
      <span className="text-[12px] text-muted">{row.word}</span>
      <span className="col-start-2 col-end-4 truncate text-[12px] leading-[18px] text-muted tabular-nums">{sub}</span>
    </button>
  );
}

/** The job list: the filters Running, Open and Archived, the repos with their job rows, the update time. On a phone it is the list screen, with a top row and the summary band. */
export function Sidebar(props: { state: State; current: string | undefined; onPick: (id: string) => void; filter: Filter; onFilter: (f: Filter) => void; babysit?: ReactNode; updated: number; phone?: boolean }) {
  const { state, current, onPick, filter, onFilter: setFilter, phone = false } = props;
  const at = new Date(props.updated);
  const now = Date.now() / 1000;
  const repos = deskRepos(state, filter);
  const next = (words: string) => filter !== "archived" && words !== "none"; // show Next merge only if it names a PR, and not under Archived
  return (
    <nav
      aria-label="Jobs by repo"
      className={cn(
        "box-border flex flex-col gap-4 bg-soft",
        phone ? "min-h-dvh px-3.5 pt-[18px] pb-5" : "w-[clamp(280px,22vw,440px)] flex-none overflow-y-auto border-r border-line px-3 pt-4",
      )}
    >
      {phone && (
        <div className="flex items-center gap-2 px-1">
          <span className="text-[15px] font-bold">agentic-dev</span>
          {state.paused && <span className="text-[12px] text-muted">Paused</span>}
          <span className="ml-auto">{props.babysit}</span>
          {LINKS.map(([key, name]) => (
            <a key={key} href={`#/${key}`} aria-label={name} className="grid size-11 flex-none place-items-center rounded-[8px] text-muted">
              <Line name={key} size={17} />
            </a>
          ))}
        </div>
      )}
      {phone && <Summary state={state} now={now} />}
      <div role="group" aria-label="Filter" className="grid grid-cols-3 gap-0.5 rounded-[8px] bg-hover p-[3px]">
        {FILTERS.map(([key, name]) => (
          <button
            key={key}
            type="button"
            aria-pressed={filter === key}
            onClick={() => setFilter(key)}
            className={cn(
              "flex h-7 cursor-pointer items-center justify-center gap-1.5 rounded-[6px] border-0 bg-transparent p-0 text-[13px] text-muted hover:text-ink max-lg:h-11",
              filter === key && "bg-white font-semibold text-ink shadow-card",
            )}
          >
            {name}
            <span className="text-[12px] font-normal text-muted tabular-nums">{filterCount(state, key)}</span>
          </button>
        ))}
      </div>
      <div className="flex flex-col gap-4">
        {repos.length === 0 && <p className="m-0 px-2 text-[13px] text-muted max-lg:px-1.5">{state.jobs.length ? FILTERS.find(([k]) => k === filter)![2] : "No job yet."}</p>}
        {repos.map((g) => (
          <section key={g.repo} aria-label={g.name} className="flex flex-col gap-0.5">
            <h2 className={cn("m-0 px-[9px] text-[13px] leading-5 font-semibold", !next(g.next) && "pb-1")} title={g.repo}>
              {g.name}
            </h2>
            {next(g.next) && <span className="px-[9px] pb-1 text-[12px] leading-[18px] text-muted">Next merge: {g.next}</span>}
            {g.rows.map((r) => (
              <JobRow key={r.job.id} row={r} current={r.job.id === current} onPick={onPick} sub={rowLine(state, r.job, now)} />
            ))}
          </section>
        ))}
      </div>
      <span className="mt-auto border-t border-line px-2 pt-2.5 pb-3 text-[12px] leading-[18px] text-muted tabular-nums max-lg:px-1.5">
        Read-only · updated {String(at.getHours()).padStart(2, "0")}:{String(at.getMinutes()).padStart(2, "0")}
      </span>
    </nav>
  );
}
