import type { State } from "@/api";
import { Action } from "@/components/Action";
import { JobPanel } from "@/components/JobPanel";
import { cn } from "@/lib/utils";
import { needRows, needsHeading, prNumber, repos, since, summary, type NeedRow, type Tone } from "@/lib/view";

export const TONE: Record<Tone, string> = { fail: "text-danger", run: "text-accent", pass: "text-pass", muted: "text-muted" };
const label = "m-0 font-mono text-label font-semibold text-muted uppercase";
const mono = "font-mono text-xs text-muted";

const clock = (t: number) => new Date(t * 1000).toLocaleString([], { weekday: "short", hour: "2-digit", minute: "2-digit" });

/** A needs-you row: type label, text, repo / branch; option buttons answer the line. */
function NeedLine({ row, login, onOpen }: { row: NeedRow; login: string | null; onOpen: () => void }) {
  const { need } = row;
  return (
    <li className="flex flex-col gap-1.5 py-3 first:pt-0 last:pb-0">
      <button type="button" onClick={onOpen} className="flex cursor-pointer flex-col gap-0.5 border-0 bg-transparent p-0 text-left text-ink">
        <span className={cn("text-xs font-semibold", need.kind === "failed" ? "text-danger" : "text-muted")}>{row.label}</span>
        <span>{need.text}</span>
        <span className={mono}>{row.where}</span>
      </button>
      {login && need.options.length > 0 && row.line && (
        <span className="flex flex-wrap gap-2">
          {need.options.map((o) => (
            <Action key={o} verb="choose" body={{ id: need.id.split(":")[0], line: row.line!, option: o }}>
              {o}
            </Action>
          ))}
        </span>
      )}
    </li>
  );
}

export function Home({ state, lastVisit, login, picked, onPick }: { state: State; lastVisit: number | null; login: string | null; picked: string | null; onPick: (id: string) => void }) {
  const rows = needRows(state);
  const s = since(state, lastVisit);
  const groups = repos(state);
  const first = rows.find((r) => r.job)?.job?.id ?? null;
  const current = state.jobs.find((j) => j.id === (picked ?? first)) ?? null;
  const pick = (id: string) => {
    onPick(id);
    if (matchMedia("(max-width: 1023px)").matches) setTimeout(() => document.getElementById("panel")?.scrollIntoView(), 0); // one column: the panel is below
  };
  return (
    <div className="grid grid-cols-1 gap-10 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
      <div className="flex min-w-0 flex-col gap-10">
        <section aria-label="Needs you" className="flex flex-col gap-4">
          <h1 className="m-0 text-2xl font-semibold">{needsHeading(rows.length)}</h1>
          {rows.length > 0 && (
            <ul className="m-0 flex list-none flex-col divide-y divide-line rounded-sm bg-soft p-5">
              {rows.map((r) => (
                <NeedLine key={r.need.id + r.need.kind} row={r} login={login} onOpen={() => r.job && pick(r.job.id)} />
              ))}
            </ul>
          )}
        </section>
        <div className="grid grid-cols-1 gap-8 sm:grid-cols-2">
          <section aria-label="Summary" className="flex flex-col gap-2">
            <h2 className={label}>Summary</h2>
            {summary(state, Date.now() / 1000).map((l) => (
              <p key={l} className="m-0">
                {l}
              </p>
            ))}
          </section>
          <section aria-label="Since your last visit" className="flex flex-col gap-2">
            <h2 className={label}>Since your last visit{lastVisit ? `, ${clock(lastVisit)}` : ""}</h2>
            {s.merged.map((j) => (
              <p key={j.id} className="m-0">
                Merged: {j.title} {prNumber(j.pr) && <span className={mono}>PR #{prNumber(j.pr)}</span>}
              </p>
            ))}
            {s.failed.map((j) => (
              <p key={j.id} className="m-0 text-danger">
                Failed: {j.title}
              </p>
            ))}
            <p className="m-0">{s.newLines === 1 ? "1 new question" : `${s.newLines} new questions`}</p>
          </section>
        </div>
        <section aria-label="Repos" className="flex flex-col gap-6">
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
          {groups.length === 0 && <p className="m-0 text-muted">No job in the queue.</p>}
        </section>
      </div>
      <aside id="panel" aria-label="Job" className="min-w-0 lg:sticky lg:top-6 lg:self-start">
        {current ? <JobPanel key={current.id} job={current} state={state} login={login} /> : <p className="m-0 text-muted">Pick a job to see it here.</p>}
      </aside>
    </div>
  );
}
