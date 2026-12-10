import { useState, type ReactNode } from "react";
import type { State } from "@/api";
import { Badge, Line } from "@/components/Icon";
import { cn } from "@/lib/utils";
import { deskRepos, rowLine, viewCount, type DeskRow, type View } from "@/lib/view";

const VIEWS: [View, string][] = [
  ["needs", "Needs you"],
  ["running", "Running"],
];
const EMPTY: Record<View | "all", string> = { needs: "No job needs you.", running: "No job runs.", all: "No job yet." };
const ROW = "flex w-full cursor-pointer items-center gap-2 rounded-[6px] border-0 bg-transparent py-[5px] pr-2 pl-7 text-left text-ink hover:bg-hover max-lg:rounded-[8px]";
const LINKS = [
  ["recurring", "Recurring"],
  ["settings", "Settings"],
] as const;

/** A job row shows a badge and the title. A phone adds a second line. The shown job is bold on a grey background. */
function JobRow({ row, current, onPick, sub }: { row: DeskRow; current: boolean; onPick: (id: string) => void; sub?: string }) {
  return (
    <button
      type="button"
      data-job={row.job.id}
      onClick={() => onPick(row.job.id)}
      aria-current={current ? "page" : undefined}
      className={cn(ROW, sub !== undefined && "items-start gap-2.5 px-2.5 py-[7px]", current && "bg-hover font-semibold")}
    >
      <Badge state={row.badge} size={sub === undefined ? 16 : 18} className={cn(sub !== undefined && "mt-px")} />
      {sub === undefined ? (
        <span className="min-w-0 flex-1 truncate">{row.job.title}</span>
      ) : (
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="truncate">{row.job.title}</span>
          <span className="truncate text-[12px] leading-[18px] font-normal text-muted">{sub}</span>
        </span>
      )}
    </button>
  );
}

const Chevron = ({ open = true }: { open?: boolean }) => (
  <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden="true" className={cn("flex-none text-muted", !open && "-rotate-90")}>
    <path d="M6 9l6 6l6-6" fill="none" stroke="currentColor" strokeWidth={2.5} strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);

/** The desk sidebar: title, the two filters, the links, the repos with their job rows, the update time. On a phone it is the list screen. The filters are chips, and the links are icons in the top bar. */
export function Sidebar(props: { state: State; tab: string; current: string | undefined; onPick: (id: string) => void; babysit: ReactNode; updated: number; phone?: boolean }) {
  const { state, tab, current, onPick, phone = false } = props;
  const [view, setView] = useState<View | null>(null);
  const [open, setOpen] = useState<string[]>([]); // repos whose Finished row is open
  const at = new Date(props.updated);
  const repos = deskRepos(state, view);
  const sub = (r: DeskRow) => (phone ? rowLine(state, r.job, Date.now() / 1000) : undefined);
  return (
    <nav
      aria-label={phone ? "Jobs by repo" : "Sidebar"}
      className={cn(
        "box-border flex flex-col bg-soft",
        phone ? "min-h-dvh gap-3 px-3.5 pt-[18px] pb-5" : "sticky top-0 h-dvh w-[272px] flex-none gap-[18px] overflow-y-auto border-r border-line px-2.5 pt-3.5 pb-6",
      )}
    >
      <div className="flex items-center gap-2.5 px-2 py-0.5 max-lg:gap-2 max-lg:px-1 max-lg:py-0">
        <span className="box-border grid size-[26px] flex-none place-items-center rounded-[7px] border border-line bg-white">
          <svg width="15" height="15" viewBox="0 0 24 24" aria-hidden="true">
            <path d="M5 7h14M5 12h14M5 17h9" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round" />
          </svg>
        </span>
        {phone ? (
          <span className="text-[15px] font-bold">vibe queue</span>
        ) : (
          <a href="#/" className="text-[15px] font-bold text-ink no-underline hover:text-ink">
            vibe queue
          </a>
        )}
        {state.paused && <span className="text-[12px] text-muted">Paused</span>}
        <span className="ml-auto">{props.babysit}</span>
        {phone &&
          LINKS.map(([key, name]) => (
            <a key={key} href={`#/${key}`} aria-label={name} className="grid size-11 flex-none place-items-center rounded-[8px] text-muted">
              <Line name={key} size={17} />
            </a>
          ))}
      </div>
      <div className="flex flex-col gap-px">
        <div role="group" aria-label="Filter" className="flex flex-col gap-px max-lg:flex-row max-lg:gap-2 max-lg:px-1">
          {VIEWS.map(([key, name]) => {
            const on = view === key;
            return (
              <button
                key={key}
                type="button"
                aria-pressed={on}
                onClick={() => setView(on ? null : key)}
                className={cn(
                  "box-border flex cursor-pointer items-center gap-2.5 rounded-[6px] border-0 bg-transparent px-2 py-[5px] text-left text-ink hover:bg-hover lg:w-full",
                  "max-lg:min-h-11 max-lg:gap-2 max-lg:rounded-full max-lg:border max-lg:border-solid max-lg:border-line max-lg:bg-white max-lg:px-2.5 max-lg:text-[13px]",
                  on && "bg-hover font-semibold max-lg:border-edge max-lg:bg-hover",
                )}
              >
                <Line name={key} size={phone ? 15 : 16} className="flex-none text-muted" />
                {name}
                <span
                  className={cn(
                    "ml-auto box-border min-w-5 rounded-full px-1.5 text-center text-[12px] leading-5 font-normal",
                    key === "needs" ? "bg-ink text-white" : "text-muted",
                  )}
                >
                  {viewCount(state, key)}
                </span>
              </button>
            );
          })}
        </div>
        {!phone &&
          LINKS.map(([key, name]) => (
          <a
            key={key}
            href={`#/${key}`}
            aria-current={tab === key ? "page" : undefined}
            className={cn("flex items-center gap-2.5 rounded-[6px] px-2 py-[5px] text-ink no-underline hover:bg-hover hover:text-ink", tab === key && "bg-hover font-semibold")}
          >
            <Line name={key} className="flex-none text-muted" />
            {name}
          </a>
        ))}
      </div>
      <div className="flex flex-col gap-3">
        {!phone && <span className="px-2 text-[12px] font-semibold text-muted">Repos</span>}
        {repos.length === 0 && <p className="m-0 px-2 text-[13px] text-muted max-lg:px-1.5">{EMPTY[view ?? "all"]}</p>}
        {repos.map((g) => {
          const shown = open.includes(g.repo);
          return (
            <section key={g.repo} aria-label={g.name} className="flex flex-col gap-px">
              <div className="flex items-center gap-2 px-2 py-[3px] max-lg:px-1.5 max-lg:py-0.5" title={g.repo}>
                <Chevron />
                <h2 className="m-0 text-[14px] font-semibold">{g.name}</h2>
                <span className="ml-auto text-[12px] text-muted">{g.rows.length}</span>
              </div>
              <span className="pr-2 pb-1 pl-7 text-[12px] leading-[18px] text-muted max-lg:pr-1.5 max-lg:pl-[26px]">Next merge: {g.next}</span>
              {g.rows.map((r) => (
                <JobRow key={r.job.id} row={r} current={r.job.id === current} onPick={onPick} sub={sub(r)} />
              ))}
              {g.finished.length > 0 && (
                <button
                  type="button"
                  aria-expanded={shown}
                  onClick={() => setOpen(shown ? open.filter((x) => x !== g.repo) : [...open, g.repo])}
                  className={cn(ROW, "text-muted max-lg:min-h-11")}
                >
                  <Chevron open={shown} />
                  Finished · {g.finished.length}
                </button>
              )}
              {shown && g.finished.map((r) => <JobRow key={r.job.id} row={r} current={r.job.id === current} onPick={onPick} sub={sub(r)} />)}
            </section>
          );
        })}
      </div>
      <span className="mt-auto px-2 text-[12px] leading-[18px] text-muted max-lg:px-1.5">
        Read-only · updated {String(at.getHours()).padStart(2, "0")}:{String(at.getMinutes()).padStart(2, "0")}
      </span>
    </nav>
  );
}
