import { useState, type ReactNode } from "react";
import { useJobFile, useLogStream, type Job, type State, type Step } from "@/api";
import { Markdown } from "@/components/Markdown";
import { cn } from "@/lib/utils";
import { evidenceFile, evidenceText, jobOf, mergeLines, prDir, prParts, repoName, shortId, statusSentence } from "@/lib/view";

const MARK = { done: "✓", running: "●", failed: "✗", todo: "○" } as const;
const MARK_TONE = { done: "text-pass", running: "text-accent", failed: "text-danger", todo: "text-muted" } as const;

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section aria-label={title} className="flex flex-col gap-2">
      <h3 className="m-0 font-mono text-label font-semibold text-muted uppercase">{title}</h3>
      {children}
    </section>
  );
}

function PrText({ job }: { job: Job }) {
  const body = useJobFile(prDir(job), "pr-body.md");
  const plain = useJobFile(body.data === null ? prDir(job) : null, "pr.md");
  const md = body.data ?? plain.data;
  if (!md) return null;
  const { fields, details } = prParts(md);
  if (!fields.length && !details) return null;
  return (
    <Section title="PR">
      <dl className="m-0 grid grid-cols-[auto_minmax(0,1fr)] gap-x-4 gap-y-1.5">
        {fields.map((f) => (
          <div key={f.label} className="contents">
            <dt className="text-muted">{f.label}</dt>
            <dd className="m-0">{f.text}</dd>
          </div>
        ))}
      </dl>
      {details && (
        <details>
          <summary className="cursor-pointer text-muted max-lg:py-3">Details</summary>
          <div className="pt-2">
            <Markdown text={details} />
          </div>
        </details>
      )}
    </Section>
  );
}

// Desk: step · cmd · result in one line; phone: the result goes under the cmd.
const ROW = "grid grid-cols-[7rem_minmax(0,1fr)] gap-x-4 py-1.5 sm:grid-cols-[7.5rem_minmax(0,1.2fr)_minmax(0,1fr)]";

/** The 3 cells of a step row: one truncated line each; an open row shows them in full. */
function StepCells({ step, open = false }: { step: Step; open?: boolean }) {
  const fail = step.state === "failed";
  const fit = open ? "[overflow-wrap:anywhere]" : "truncate";
  return (
    <>
      <span className={cn("truncate", fail && "text-danger")}>
        <span className={MARK_TONE[step.state]}>{MARK[step.state]}</span> {step.name}
      </span>
      <span className={cn(fit, "font-mono text-xs leading-[22px]")}>{step.cmd}</span>
      <span className={cn(fit, "col-start-2 sm:col-start-auto", fail ? "text-danger" : "text-muted")}>{step.text}</span>
    </>
  );
}

/** A step's evidence, fetched when shown, then every 3 s while the step runs. */
export function Evidence({ step, file }: { step: Step; file: string }) {
  const text = useJobFile(step.dir, file, step.state === "running").data;
  const shown = text ? evidenceText(step, text) : "";
  return (
    <div className="pt-1 pb-3">
      {!shown ? (
        <p className="m-0 text-muted">No evidence yet.</p>
      ) : file === "round-details.md" ? (
        <Markdown text={shown} />
      ) : (
        <pre className="m-0 max-h-72 overflow-y-auto rounded-[8px] bg-soft px-4 py-3.5 font-mono text-xs leading-[18px] whitespace-pre-wrap">{shown}</pre>
      )}
    </div>
  );
}

function StepRow({ step }: { step: Step }) {
  const file = evidenceFile(step);
  const [open, setOpen] = useState(false);
  if (!file) {
    return (
      <div className={cn(ROW, "border-t border-line pl-4")}>
        <StepCells step={step} />
      </div>
    );
  }
  return (
    <details className="border-t border-line" onToggle={(e) => setOpen(e.currentTarget.open)}>
      <summary className={cn(ROW, "cursor-pointer list-none pl-4 max-lg:min-h-11 hover:bg-soft [&::-webkit-details-marker]:hidden")}>
        <StepCells step={step} open={open} />
      </summary>
      {open && (
        <div className="pl-4">
          <Evidence key={step.state} step={step} file={file} />
        </div>
      )}
    </details>
  );
}

/** One row per step: mark and name, cmd, result; a row with a dir opens on its evidence. */
function StepTable({ steps }: { steps: Step[] }) {
  return (
    <div className="flex flex-col">
      <div className={cn(ROW, "pl-4 font-mono text-label text-muted uppercase")} aria-hidden="true">
        <span>Step</span>
        <span>Ran</span>
        <span className="hidden sm:block">Result</span>
      </div>
      {steps.map((s, i) => (
        <StepRow key={`${s.name}:${s.dir ?? i}`} step={s} />
      ))}
    </div>
  );
}

/** The log of the job's newest dir; for a stopped job, the stream sends the last 30 lines and ends. */
export function useJobLog(job: Job) {
  const dirs = [...new Set([job.id, ...job.steps.flatMap((s) => (s.dir ? [s.dir] : []))])];
  const lastDir = dirs[dirs.length - 1]; // the job's state is this dir's: a review round or verify runs here
  const last = useLogStream(job.started_at ? lastDir : null);
  // A review or verify dir's log holds no agent text until a fix runs (the reviewer streams to review.json): show the job agent's log.
  const base = useLogStream(job.started_at && lastDir !== job.id && !last.length ? job.id : null);
  return last.length ? last : base;
}

/** The right column (a phone: the sheet): one job, read-only; a session acts on it. */
export function JobPanel({ job, state, className }: { job: Job; state: State; className?: string }) {
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const status = statusSentence(job, needs, state);
  const merge = mergeLines(job);
  const pr = job.pr?.startsWith("http") ? job.pr : null;
  const link = job.link && /^https?:\/\//.test(job.link) ? job.link : null;
  const log = useJobLog(job);
  return (
    <article aria-label={job.title} className={cn("flex flex-col gap-6 rounded-sm border border-line bg-white p-6", className)}>
      <header className="flex flex-col gap-2">
        <span className="font-mono text-xs text-muted">
          {repoName(job.repo)} / {shortId(job)}
        </span>
        <h2 className="m-0 text-lg leading-6 font-semibold">{job.title}</h2>
        <p className={cn("m-0", status.fail && "text-danger")}>{status.text}</p>
        {(pr || link) && (
          <p className="m-0 flex flex-wrap gap-4 text-[13px] max-lg:text-[15px] max-lg:[&>a]:py-3">
            {pr && (
              <a href={pr} target="_blank" rel="noreferrer">
                PR ↗
              </a>
            )}
            {link && (
              <a href={link} target="_blank" rel="noreferrer">
                Job page ↗
              </a>
            )}
          </p>
        )}
      </header>
      {needs.length > 0 && (
        <Section title="Needs you">
          {needs.map((n) => (
            <div key={n.id + n.kind} className="flex flex-col gap-2">
              <p className={cn("m-0", n.kind === "failed" && "text-danger")}>{n.text}</p>
              {n.options.length > 0 && <p className="m-0 text-muted">Options: {n.options.join(" · ")}</p>}
            </div>
          ))}
        </Section>
      )}
      {job.steps.length > 0 && (
        <Section title="Steps">
          <StepTable steps={job.steps} />
        </Section>
      )}
      {log.length > 0 && (
        <Section title="Log">
          <pre className="m-0 max-h-72 overflow-y-auto rounded-sm bg-soft p-3 font-mono text-xs whitespace-pre-wrap">{log.join("\n")}</pre>
        </Section>
      )}
      {merge && (
        <Section title="Merge">
          <p className="m-0 font-mono text-xs">{merge[0]}</p>
          <p className="m-0">{merge[1]}</p>
        </Section>
      )}
      {pr && <PrText job={job} />}
    </article>
  );
}
