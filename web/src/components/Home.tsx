import { useEffect, useLayoutEffect, useRef, useState } from "react";
import type { Job, State } from "@/api";
import { Icon } from "@/components/Icon";
import { JobPanel } from "@/components/JobPanel";
import { cn } from "@/lib/utils";
import { filterCount, repos, stateGroups, summary, summaryLine, type Filter, type PhoneRow, type Tone } from "@/lib/view";

export const TONE: Record<Tone, string> = { fail: "text-danger", run: "text-accent", pass: "text-pass", muted: "text-muted" };
const label = "m-0 font-mono text-label font-semibold text-muted uppercase";
const mono = "font-mono text-xs text-muted";

const FILTERS: [Filter, string, string][] = [
  ["running", "Running", "No job runs."],
  ["open", "Open", "No open job."],
  ["finished", "Finished", "No finished job."],
];

/** A job row of the phone: mark, title, `repo · PR #n · …`. */
function Row({ row, onOpen }: { row: PhoneRow; onOpen: (id: string) => void }) {
  return (
    <button
      type="button"
      onClick={() => onOpen(row.job.id)}
      className="flex min-h-[62px] w-full cursor-pointer items-center gap-3.5 border-0 border-t border-line bg-transparent px-3.5 py-2.5 text-left text-ink first:border-t-0 active:bg-hover"
    >
      <Icon name={row.mark} className={cn("flex-none", TONE[row.tone])} />
      <span className="flex min-w-0 flex-1 flex-col">
        <span className="truncate text-[17px] leading-6">{row.job.title}</span>
        <span className="truncate text-[15px] leading-[21px] text-muted">{row.meta}</span>
      </span>
    </button>
  );
}

/** The job over the list: a modal dialog; the x and the back gesture close it. */
function Sheet({ job, state }: { job: Job; state: State }) {
  const ref = useRef<HTMLDialogElement>(null);
  useLayoutEffect(() => {
    const d = ref.current!;
    d.showModal();
    return () => d.close(); // before React removes it: focus goes back to the row that opened it
  }, []);
  useEffect(() => {
    if (history.state?.sheet !== job.id) history.pushState({ sheet: job.id }, ""); // back closes the sheet, not the page
  }, [job.id]);
  return (
    <dialog
      ref={ref}
      aria-label={job.title}
      onCancel={(e) => {
        e.preventDefault();
        history.back();
      }}
      className="m-0 mt-auto box-border max-h-[calc(100dvh-64px)] w-full max-w-none overflow-y-auto rounded-t-sm border-0 bg-white p-0 pr-[env(safe-area-inset-right)] pb-[env(safe-area-inset-bottom)] pl-[env(safe-area-inset-left)] text-ink backdrop:bg-ink/40"
    >
      <div className="sticky top-0 z-10 flex justify-end bg-white px-2 pt-2">
        <button type="button" aria-label="Close" onClick={() => history.back()} className="grid size-11 cursor-pointer place-items-center border-0 bg-transparent text-muted">
          <Icon name="close" />
        </button>
      </div>
      <JobPanel job={job} state={state} className="rounded-none border-0 px-5 pt-0 pb-8" />
    </dialog>
  );
}

/** The phone Home: the summary line, the open jobs by state, then a row that shows the finished jobs. */
function PhoneHome({ state }: { state: State }) {
  // The open sheet follows the history entry: back, forward and a reload open or close it.
  const [open, setOpen] = useState<string | null>(() => history.state?.sheet ?? null);
  const [showFinished, setShowFinished] = useState(false);
  const { groups, finished } = stateGroups(state);
  const job = state.jobs.find((j) => j.id === open);
  const live = useRef(false);
  useEffect(() => {
    live.current = true;
    const on = () => setOpen(history.state?.sheet ?? null);
    addEventListener("popstate", on);
    return () => {
      live.current = false;
      removeEventListener("popstate", on);
      // The page got wide with the sheet open: drop its entry. The timeout skips StrictMode's remount.
      setTimeout(() => {
        if (!live.current && history.state?.sheet) history.back();
      });
    };
  }, []);
  useEffect(() => {
    if (open && !job && history.state?.sheet === open) history.back(); // its job left the state: drop the entry
  }, [open, job]);
  return (
    <div className="flex flex-col gap-5">
      <section aria-label="Summary">
        <p className="m-0 text-[15px] text-muted">{summaryLine(state, Date.now() / 1000)}</p>
      </section>
      {groups.map((g) => (
        <section key={g.name} aria-label={g.name} className="flex flex-col gap-2">
          <h2 className={cn(label, "flex justify-between", g.name === "Needs you" && "text-danger")}>
            {g.name} <span>{g.rows.length}</span>
          </h2>
          <div className="rounded-sm border border-line bg-white">
            {g.rows.map((r) => (
              <Row key={r.job.id} row={r} onOpen={setOpen} />
            ))}
          </div>
        </section>
      ))}
      <section aria-label="Finished" className="rounded-sm border border-line bg-white">
        <button
          type="button"
          aria-expanded={showFinished}
          onClick={() => setShowFinished(!showFinished)}
          className="flex min-h-[52px] w-full cursor-pointer items-center border-0 bg-transparent px-3.5 text-left text-[17px] text-ink active:bg-hover"
        >
          Finished · {finished.length}
          <Icon name="fwd" size={20} className={cn("ml-auto text-edge", showFinished && "rotate-90")} />
        </button>
        {showFinished && (
          <div className="border-t border-line">
            {finished.map((r) => (
              <Row key={r.job.id} row={r} onOpen={setOpen} />
            ))}
          </div>
        )}
      </section>
      {job && <Sheet key={job.id} job={job} state={state} />}
    </div>
  );
}

export function Home({ state, picked, onPick, phone }: { state: State; picked: string | null; onPick: (id: string) => void; phone: boolean }) {
  const [filter, setFilter] = useState<Filter>("running");
  if (phone) return <PhoneHome state={state} />;
  const groups = repos(state, filter);
  const current = state.jobs.find((j) => j.id === (picked ?? groups[0]?.rows[0]?.job.id)) ?? null;
  return (
    <div className="grid grid-cols-1 gap-10 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
      <div className="flex min-w-0 flex-col gap-10">
        <section aria-label="Summary" className="flex flex-col gap-2">
          <h2 className={label}>Summary</h2>
          {summary(state, Date.now() / 1000).map((l) => (
            <p key={l} className="m-0">
              {l}
            </p>
          ))}
        </section>
        <section aria-label="Repos" className="flex flex-col gap-6">
          <div role="group" aria-label="Filter" className="flex flex-wrap gap-1">
            {FILTERS.map(([key, name]) => (
              <button
                key={key}
                type="button"
                aria-pressed={filter === key}
                onClick={() => setFilter(key)}
                className={cn("cursor-pointer rounded-sm border-0 bg-transparent px-3 py-1 text-muted hover:bg-hover hover:text-ink", filter === key && "bg-hover font-semibold text-ink")}
              >
                {name} <span className="font-mono text-xs">{filterCount(state, key)}</span>
              </button>
            ))}
          </div>
          {groups.map((g) => (
            <div key={g.repo} role="group" aria-label={g.name} className="flex flex-col gap-1">
              <h2 className="m-0 flex items-baseline gap-2 font-mono text-[13px] font-semibold" title={g.repo}>
                {g.name} <span className="font-normal text-muted">{g.rows.length}</span>
              </h2>
              {g.rows.map((r) => (
                <button
                  key={r.job.id}
                  type="button"
                  onClick={() => onPick(r.job.id)}
                  aria-current={r.job.id === current?.id ? "true" : undefined}
                  className="-mx-2 flex cursor-pointer items-start gap-4 rounded-sm border-0 bg-transparent px-2 py-2 text-left text-ink hover:bg-hover aria-[current]:bg-hover"
                >
                  <span className="flex min-w-0 flex-1 flex-col">
                    <span className="truncate">{r.job.title}</span>
                    <span className={cn(mono, "truncate")}>{r.meta}</span>
                  </span>
                  <span className={cn("flex-none text-[13px]", TONE[r.tone])}>{r.word}</span>
                </button>
              ))}
            </div>
          ))}
          {groups.length === 0 && <p className="m-0 text-muted">{FILTERS.find(([k]) => k === filter)![2]}</p>}
        </section>
      </div>
      <aside aria-label="Job" className="min-w-0 lg:sticky lg:top-6 lg:self-start">
        {current ? <JobPanel key={current.id} job={current} state={state} /> : <p className="m-0 text-muted">Pick a job to see it here.</p>}
      </aside>
    </div>
  );
}
