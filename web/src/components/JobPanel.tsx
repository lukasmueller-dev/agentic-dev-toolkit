import { useState, type ReactNode } from "react";
import { useJobFile, useLogStream, type Job, type State } from "@/api";
import { Action } from "@/components/Action";
import { Markdown } from "@/components/Markdown";
import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";
import { dropVerb, jobOf, mergeLines, prDir, prParts, repoName, shortId, statusSentence } from "@/lib/view";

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

/** Retry: the note field opens only after the click. */
function Retry({ id }: { id: string }) {
  const [open, setOpen] = useState(false);
  const [note, setNote] = useState("");
  if (!open)
    return (
      <Button variant="outline" size="sm" onClick={() => setOpen(true)}>
        Retry with note
      </Button>
    );
  return (
    <span className="flex w-full flex-col gap-2">
      <textarea
        aria-label="Note"
        autoFocus
        rows={3}
        value={note}
        onChange={(e) => setNote(e.target.value)}
        className="rounded-sm border border-line-strong bg-white p-2 font-sans text-sm text-ink"
      />
      <span className="flex gap-2">
        <Action verb="retry" variant="default" body={note.trim() ? { id, note: note.trim() } : { id }} onDone={() => setOpen(false)}>
          Retry
        </Action>
        <Button variant="ghost" size="sm" onClick={() => setOpen(false)}>
          Cancel
        </Button>
      </span>
    </span>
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
          <summary className="cursor-pointer text-muted">Details</summary>
          <div className="pt-2">
            <Markdown text={details} />
          </div>
        </details>
      )}
    </Section>
  );
}

/** The right column: one job, its decisions first. */
export function JobPanel({ job, state, login }: { job: Job; state: State; login: string | null }) {
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const status = statusSentence(job, needs);
  const merge = mergeLines(job);
  const drop = dropVerb(job.state);
  const pr = job.pr?.startsWith("http") ? job.pr : null;
  const link = job.link && /^https?:\/\//.test(job.link) ? job.link : null;
  const dirs = [...new Set([job.id, ...job.steps.flatMap((s) => (s.dir ? [s.dir] : []))])]; // archive moves one dir
  const lastDir = dirs[dirs.length - 1]; // the job's state is this dir's: a review round or verify runs here
  const log = useLogStream(job.state === "running" ? lastDir : null);
  return (
    <article aria-label={job.title} className="flex flex-col gap-6 rounded-sm border border-line bg-white p-6">
      <header className="flex flex-col gap-2">
        <span className="font-mono text-xs text-muted">
          {repoName(job.repo)} / {shortId(job)}
        </span>
        <h2 className="m-0 text-lg leading-6 font-semibold">{job.title}</h2>
        <p className={cn("m-0", status.fail && "text-danger")}>{status.text}</p>
        <p className="m-0 flex flex-wrap gap-4 text-[13px]">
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
          <a href={`api/job/${lastDir}/log`} target="_blank" rel="noreferrer">
            Log ↗
          </a>
        </p>
      </header>
      {needs.length > 0 && (
        <Section title="Needs you">
          {needs.map((n) => (
            <div key={n.id + n.kind} className="flex flex-col gap-2">
              <p className={cn("m-0", n.kind === "failed" && "text-danger")}>{n.text}</p>
              {login && n.kind === "line" && n.options.length > 0 && (
                <span className="flex flex-wrap gap-2">
                  {n.options.map((o) => (
                    <Action key={o} verb="choose" body={{ id: n.id.split(":")[0], line: n.id.split(":")[1], option: o }}>
                      {o}
                    </Action>
                  ))}
                </span>
              )}
            </div>
          ))}
        </Section>
      )}
      {job.steps.length > 0 && (
        <Section title="Steps">
          <p className="m-0 flex flex-wrap gap-x-4 gap-y-1">
            {job.steps.map((s, i) => (
              <span key={i} title={s.text || undefined}>
                <span className={MARK_TONE[s.state]}>{MARK[s.state]}</span> {s.name}
              </span>
            ))}
          </p>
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
      {login && (
        <footer className="flex flex-wrap items-start gap-2 border-t border-line pt-4">
          {pr && job.state === "done" && job.merge.blocks.length === 0 && (
            <Action verb="merge" variant="default" body={{ pr }}>
              Merge
            </Action>
          )}
          {job.state === "staged" && (
            <Action verb="start" variant="default" body={{ id: job.id }}>
              Start
            </Action>
          )}
          {["done", "blocked", "failed", "skipped"].includes(job.state) && <Retry id={lastDir} />}
          {drop && (
            <Action verb={drop} variant="danger" body={drop === "archive" ? dirs.map((id) => ({ id })) : { id: lastDir }} confirm={`Drop ${shortId(job)} (${repoName(job.repo)})?`}>
              Drop
            </Action>
          )}
        </footer>
      )}
    </article>
  );
}
