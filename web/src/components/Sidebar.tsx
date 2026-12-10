import { useState, type ReactNode } from "react";
import type { State } from "@/api";
import { Badge, Line } from "@/components/Icon";
import { cn } from "@/lib/utils";
import { deskRepos, viewCount, type DeskRow, type View } from "@/lib/view";

const VIEWS: [View, string][] = [
  ["needs", "Needs you"],
  ["running", "Running"],
];
const ROW = "flex w-full cursor-pointer items-center gap-2 rounded-[6px] border-0 bg-transparent py-[5px] pr-2 pl-7 text-left text-ink hover:bg-hover";

/** A job row: badge and title; the shown job is bold on a grey ground. */
function JobRow({ row, current, onPick }: { row: DeskRow; current: boolean; onPick: (id: string) => void }) {
  return (
    <button type="button" onClick={() => onPick(row.job.id)} aria-current={current ? "page" : undefined} className={cn(ROW, current && "bg-hover font-semibold")}>
      <Badge state={row.badge} />
      <span className="min-w-0 flex-1 truncate">{row.job.title}</span>
    </button>
  );
}

const Chevron = ({ open = true }: { open?: boolean }) => (
  <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden="true" className={cn("flex-none text-muted", !open && "-rotate-90")}>
    <path d="M6 9l6 6l6-6" fill="none" stroke="currentColor" strokeWidth={2.5} strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);

/** The desk sidebar: title, the two views, the links, the repos with their job rows, the update time. */
export function Sidebar(props: { state: State; tab: string; current: string | undefined; onPick: (id: string) => void; babysit: ReactNode; updated: number }) {
  const { state, tab, current, onPick } = props;
  const [view, setView] = useState<View | null>(null);
  const [open, setOpen] = useState<string[]>([]); // repos whose Finished row is open
  const at = new Date(props.updated);
  return (
    <nav aria-label="Sidebar" className="sticky top-0 box-border flex h-dvh w-[272px] flex-none flex-col gap-[18px] overflow-y-auto border-r border-line bg-soft px-2.5 pt-3.5 pb-6">
      <div className="flex items-center gap-2.5 px-2 py-0.5">
        <span className="box-border grid size-[26px] flex-none place-items-center rounded-[7px] border border-line bg-white">
          <svg width="15" height="15" viewBox="0 0 24 24" aria-hidden="true">
            <path d="M5 7h14M5 12h14M5 17h9" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round" />
          </svg>
        </span>
        <span className="text-[15px] font-bold">vibe queue</span>
        {state.paused && <span className="text-[12px] text-muted">Paused</span>}
        <span className="ml-auto">{props.babysit}</span>
      </div>
      <div className="flex flex-col gap-px">
        <div role="group" aria-label="Filter" className="flex flex-col gap-px">
          {VIEWS.map(([key, name]) => {
            const on = view === key;
            return (
              <button
                key={key}
                type="button"
                aria-pressed={on}
                onClick={() => setView(on ? null : key)}
                className={cn("box-border flex w-full cursor-pointer items-center gap-2.5 rounded-[6px] border-0 bg-transparent px-2 py-[5px] text-left text-ink hover:bg-hover", on && "bg-hover font-semibold")}
              >
                <Line name={key} className="flex-none text-muted" />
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
        {(["recurring", "settings"] as const).map((key) => (
          <a
            key={key}
            href={`#/${key}`}
            aria-current={tab === key ? "page" : undefined}
            className={cn("flex items-center gap-2.5 rounded-[6px] px-2 py-[5px] text-ink no-underline hover:bg-hover hover:text-ink", tab === key && "bg-hover font-semibold")}
          >
            <Line name={key} className="flex-none text-muted" />
            {key === "recurring" ? "Recurring" : "Settings"}
          </a>
        ))}
      </div>
      <div className="flex flex-col gap-3">
        <span className="px-2 text-[12px] font-semibold text-muted">Repos</span>
        {deskRepos(state, view).map((g) => {
          const shown = open.includes(g.repo);
          return (
            <section key={g.repo} aria-label={g.name} className="flex flex-col gap-px">
              <div className="flex items-center gap-2 px-2 py-[3px]" title={g.repo}>
                <Chevron />
                <h2 className="m-0 text-[14px] font-semibold">{g.name}</h2>
                <span className="ml-auto text-[12px] text-muted">{g.rows.length}</span>
              </div>
              <span className="pr-2 pb-1 pl-7 text-[12px] leading-[18px] text-muted">Next merge: {g.next}</span>
              {g.rows.map((r) => (
                <JobRow key={r.job.id} row={r} current={r.job.id === current} onPick={onPick} />
              ))}
              {g.finished.length > 0 && (
                <button
                  type="button"
                  aria-expanded={shown}
                  onClick={() => setOpen(shown ? open.filter((x) => x !== g.repo) : [...open, g.repo])}
                  className={cn(ROW, "text-muted")}
                >
                  <Chevron open={shown} />
                  Finished · {g.finished.length}
                </button>
              )}
              {shown && g.finished.map((r) => <JobRow key={r.job.id} row={r} current={r.job.id === current} onPick={onPick} />)}
            </section>
          );
        })}
      </div>
      <span className="mt-auto px-2 text-[12px] leading-[18px] text-muted">
        Read-only · updated {String(at.getHours()).padStart(2, "0")}:{String(at.getMinutes()).padStart(2, "0")}
      </span>
    </nav>
  );
}
