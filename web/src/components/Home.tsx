import { useState } from "react";
import type { State } from "@/api";
import { JobPanel } from "@/components/JobPanel";
import { cn } from "@/lib/utils";
import { filterCount, repos, summary, type Filter, type Tone } from "@/lib/view";

export const TONE: Record<Tone, string> = { fail: "text-danger", run: "text-accent", pass: "text-pass", muted: "text-muted" };
const label = "m-0 font-mono text-label font-semibold text-muted uppercase";
const mono = "font-mono text-xs text-muted";

const FILTERS: [Filter, string, string][] = [
  ["running", "Running", "No job runs."],
  ["open", "Open", "No open job."],
  ["finished", "Finished", "No finished job."],
];

export function Home({ state, picked, onPick }: { state: State; picked: string | null; onPick: (id: string) => void }) {
  const [filter, setFilter] = useState<Filter>("running");
  const groups = repos(state, filter);
  const current = state.jobs.find((j) => j.id === (picked ?? groups[0]?.rows[0]?.job.id)) ?? null;
  const pick = (id: string) => {
    onPick(id);
    if (matchMedia("(max-width: 1023px)").matches) setTimeout(() => document.getElementById("panel")?.scrollIntoView(), 0); // one column: the panel is below
  };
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
                  onClick={() => pick(r.job.id)}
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
      <aside id="panel" aria-label="Job" className="min-w-0 lg:sticky lg:top-6 lg:self-start">
        {current ? <JobPanel key={current.id} job={current} state={state} /> : <p className="m-0 text-muted">Pick a job to see it here.</p>}
      </aside>
    </div>
  );
}
