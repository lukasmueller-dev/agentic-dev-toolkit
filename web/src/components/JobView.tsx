import { useState, type ReactNode } from "react";
import { useJobFile, type Job, type State } from "@/api";
import { Badge, badgeWord, Line } from "@/components/Icon";
import { Evidence, useJobLog } from "@/components/JobPanel";
import { Markdown } from "@/components/Markdown";
import { cn } from "@/lib/utils";
import { evidenceFile, jobOf, mergeWords, prDir, prNumber, prParts, repoName, stages, stageWords, statusSentence, stateWord, timeWords, type Badge as BadgeKey, type Stage } from "@/lib/view";

const H2 = "m-0 text-[20px] leading-7 font-bold";
const Chevron = () => (
  <svg width="14" height="14" viewBox="0 0 24 24" aria-hidden="true" className="flex-none self-center">
    <path d="M6 9l6 6l6-6" fill="none" stroke="currentColor" strokeWidth={2.5} strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);

/** The status pill: what the job badge means, in ink or grey. */
function Pill({ job, badge }: { job: Job; badge: BadgeKey }) {
  // A done job with a fail badge (a red check) reads Failed; failed, skipped and closed jobs keep their own word.
  const text = badge === "ask" ? "Needs you" : badge === "fail" && job.state === "done" ? "Failed" : stateWord(job.state).word;
  const tone = badge === "ask" || badge === "fail" ? "bg-ink text-white" : badge === "run" ? "bg-hover text-ink" : "bg-soft text-muted";
  return <span className={cn("inline-block rounded-[6px] px-2 font-semibold", tone)}>{text}</span>;
}

// Stage tile classes: queued and to-do tiles are muted, and a tile not in this job is white with a dashed border.
const TILE: Record<BadgeKey, string> = {
  done: "bg-soft text-ink border-soft",
  run: "bg-soft text-ink border-soft",
  fail: "bg-soft text-ink border-soft",
  ask: "bg-soft text-ink border-soft",
  wait: "bg-soft text-muted border-soft",
  todo: "bg-soft text-muted border-soft",
  skip: "bg-white text-edge border-line-strong border-dashed",
};

/** The six stage cards, joined by a dotted line that is dark up to the last done stage. */
function Pipeline({ list, sel, onPick }: { list: Stage[]; sel: string; onPick: (key: Stage["key"]) => void }) {
  let dark = false;
  return (
    <ol className="m-0 flex list-none items-stretch overflow-x-auto p-0.5">
      {list.map((s, i) => {
        if (s.state !== "skip") dark = s.state === "done";
        return (
          <li key={s.key} className="flex min-w-[112px] flex-1 items-center">
            <button
              type="button"
              aria-pressed={s.key === sel}
              onClick={() => onPick(s.key)}
              className={cn(
                "box-border flex min-w-0 flex-1 cursor-pointer flex-col gap-1.5 self-stretch rounded-[10px] border border-line bg-white p-3 text-left text-[14px] leading-5 text-ink",
                s.key === sel && "shadow-[0_0_0_2px_var(--color-accent)]",
              )}
            >
              <span className="flex items-center justify-between">
                <span className={cn("box-border grid size-[30px] flex-none place-items-center rounded-[8px] border-[1.5px]", TILE[s.state])}>
                  <Line name={s.key} />
                </span>
                <Badge state={s.state} size={20} />
              </span>
              <span className="font-semibold">{s.name}</span>
              <span className="text-[13px] leading-[18px]">{s.label || badgeWord(s.state)}</span>
              <span className="text-[12px] leading-4 text-muted">{s.note}</span>
            </button>
            {i < list.length - 1 && <span aria-hidden="true" className={cn("w-[18px] flex-none border-t-2 border-dotted", dark ? "border-muted" : "border-line-strong")} />}
          </li>
        );
      })}
    </ol>
  );
}

/** The evidence of each step in the selected stage; the merge stage shows the merge line in words. */
function StageEvidence({ stage, merge }: { stage: Stage; merge: string }) {
  // app and blast-radius share one verify dir and one **V** section, so show it once.
  const shown = stage.steps.flatMap((s) => {
    const file = evidenceFile(s);
    return file ? [{ s, file }] : [];
  }).filter((x, i, all) => all.findIndex((y) => y.s.dir === x.s.dir && y.file === x.file) === i);
  const fallback = stage.key === "merge" ? merge : stage.state === "skip" ? "Not in this job." : "No evidence yet.";
  return (
    <section aria-label="Stage" className="flex flex-col gap-1.5">
      <div className="flex flex-wrap items-baseline gap-x-2.5 gap-y-1">
        <Chevron />
        <span className="font-semibold">{stage.label ? `${stage.name} · ${stage.label}` : stage.name}</span>
        <span className="text-muted">{stage.note || badgeWord(stage.state)}</span>
      </div>
      <div className="ml-6">
        {shown.length ? shown.map(({ s, file }) => <Evidence key={`${s.name}:${s.dir}:${s.state}`} step={s} file={file} />) : <p className="m-0 pt-1 pb-3 text-muted">{fallback}</p>}
      </div>
    </section>
  );
}

/** The PR text: Changed, Why and Trust; the details fold. */
function PrText({ job }: { job: Job }) {
  const body = useJobFile(prDir(job), "pr-body.md");
  const plain = useJobFile(body.data === null ? prDir(job) : null, "pr.md");
  const md = body.data ?? plain.data;
  const { fields, details } = md ? prParts(md) : { fields: [], details: "" };
  if (!fields.length && !details) return null;
  return (
    <section aria-label="PR text" className="flex flex-col gap-2">
      <h2 className={H2}>PR text</h2>
      {fields.map((f) => (
        <p key={f.label} className="m-0">
          <strong>{f.label}:</strong> {f.text}
        </p>
      ))}
      {details && (
        <details>
          <summary className="cursor-pointer text-muted">Details</summary>
          <div className="pt-2">
            <Markdown text={details} />
          </div>
        </details>
      )}
    </section>
  );
}

function Field({ name, children }: { name: string; children: ReactNode }) {
  return (
    <>
      <dt className="py-1 text-muted">{name}</dt>
      <dd className="m-0 py-1">{children}</dd>
    </>
  );
}

/** The desk's main area: one job, read-only; its pipeline in the center. */
export function JobView({ job, state, now }: { job: Job; state: State; now: number }) {
  const { stages: list, badge, focus } = stages(state, job);
  const [picked, setPicked] = useState<Stage["key"] | null>(null); // the clicked stage; null follows the job's focus stage
  const sel = list.find((s) => s.key === (picked ?? focus))!;
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const pr = job.pr?.startsWith("http") ? job.pr : null;
  const link = job.link && /^https?:\/\//.test(job.link) ? job.link : null;
  const merge = mergeWords(state, job, now);
  const log = useJobLog(job);
  const focusStage = list.find((s) => s.key === focus)!;
  return (
    <div className="flex min-w-0 flex-1 flex-col bg-white">
      <div className="flex items-center gap-2 px-5 py-3 text-[13px] text-muted">
        <span title={job.repo}>{repoName(job.repo)}</span>
        <span>/</span>
        <span className="min-w-0 truncate text-ink">{job.title}</span>
        <span className="ml-auto flex flex-none gap-4">
          {link && (
            <a href={link} target="_blank" rel="noreferrer">
              Job page ↗
            </a>
          )}
          {pr && (
            <a href={pr} target="_blank" rel="noreferrer">
              PR #{prNumber(pr)} ↗
            </a>
          )}
        </span>
      </div>
      <article aria-label={job.title} className="mx-auto box-border flex w-full max-w-[1000px] flex-col gap-5 px-12 pt-6 pb-14 text-[15px] leading-6">
        <span className="relative grid size-[60px] flex-none place-items-center self-start rounded-[14px] bg-soft">
          <Line name={focusStage.key} size={28} width={1.8} />
          <Badge state={badge} size={22} className="absolute -right-1.5 -bottom-1.5" />
        </span>
        <h1 className="m-0 text-[32px] leading-10 font-bold">{job.title}</h1>
        <dl className="m-0 grid grid-cols-[150px_minmax(0,1fr)] gap-x-3 gap-y-1 text-[14px] leading-[22px]">
          <Field name="Status">
            <Pill job={job} badge={badge} /> <span className="text-muted">{statusSentence(job, needs, state).text}</span>
          </Field>
          <Field name="Stage">{stageWords(job, focusStage)}</Field>
          <Field name="Time">{timeWords(job, now)}</Field>
          <Field name="Merge">{merge}</Field>
        </dl>
        {needs.map((n) => (
          <aside key={n.id + n.kind} aria-label="Needs you" className="flex items-start gap-3 rounded-[10px] bg-soft px-4 py-3.5">
            <span className="grid size-7 flex-none place-items-center rounded-[8px] bg-ink font-bold text-white" aria-hidden="true">
              ?
            </span>
            <span className="flex flex-col">
              <span className="font-semibold">{n.text}</span>
              {n.options.length > 0 && <span className="text-[14px] text-muted">Options: {n.options.join(" · ")}</span>}
            </span>
          </aside>
        ))}
        <div className="h-px bg-line" />
        <h2 className={H2}>Pipeline</h2>
        <Pipeline list={list} sel={sel.key} onPick={setPicked} />
        <StageEvidence stage={sel} merge={merge} />
        {log.length > 0 && (
          <section aria-label="Log" className="flex flex-col gap-1.5">
            <div className="flex items-center gap-2.5">
              <Chevron />
              <span className="font-semibold">{job.state === "running" ? "Live log" : "Log"}</span>
              {job.state === "running" && <span role="img" aria-label="live" className="size-[7px] animate-pulse-dot rounded-full bg-ink" />}
            </div>
            <pre className="m-0 ml-6 max-h-72 overflow-y-auto rounded-[8px] bg-soft px-4 py-3.5 font-mono text-xs leading-[18px] whitespace-pre-wrap">{log.join("\n")}</pre>
          </section>
        )}
        {pr && <PrText job={job} />}
      </article>
    </div>
  );
}
