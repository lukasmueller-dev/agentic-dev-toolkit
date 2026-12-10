import { useRef, useState } from "react";
import { useJobFile, useLogStream, type Job, type State, type Step } from "@/api";
import { Badge, badgeWord, Line } from "@/components/Icon";
import { Markdown } from "@/components/Markdown";
import { cn } from "@/lib/utils";
import { evidenceFile, evidenceText, jobOf, mergeWords, pillWord, prDir, prNumber, prParts, queuedWords, repoName, stages, type Badge as BadgeKey, type Stage } from "@/lib/view";

const H2 = "m-0 text-[16px] leading-6 font-bold max-lg:leading-[22px]";
// The path row's links: buttons on the desk, 44 px targets on a phone.
const PATH_LINK =
  "max-lg:inline-flex max-lg:min-h-11 max-lg:items-center lg:flex lg:h-[26px] lg:items-center lg:rounded-[6px] lg:border lg:border-line-strong lg:bg-white lg:px-2.5 lg:text-[12px] lg:font-semibold lg:no-underline lg:shadow-card lg:hover:border-edge";
const PRE = "m-0 max-h-72 overflow-y-auto rounded-[8px] bg-soft px-4 py-3.5 font-mono text-xs leading-[18px] whitespace-pre-wrap max-lg:px-3 max-lg:py-2.5 max-lg:text-[11px] max-lg:leading-4";
/** A chevron that points down, or points right when `closed`. */
const Chevron = ({ closed = false }: { closed?: boolean }) => (
  <svg width="14" height="14" viewBox="0 0 24 24" aria-hidden="true" className={cn("flex-none self-center", closed && "-rotate-90")}>
    <path d="M6 9l6 6l6-6" fill="none" stroke="currentColor" strokeWidth={2.5} strokeLinecap="round" strokeLinejoin="round" />
  </svg>
);

/** The status pill: what the job badge means, in ink or grey. */
function Pill({ job, badge }: { job: Job; badge: BadgeKey }) {
  const text = pillWord(job, badge);
  const tone = badge === "ask" || badge === "fail" ? "bg-ink text-white" : badge === "run" ? "bg-hover text-ink" : "bg-soft text-muted";
  return (
    <span data-testid="pill" className={cn("flex-none rounded-[6px] px-2.5 text-[13px] leading-[26px] font-semibold max-lg:px-[7px] max-lg:text-[12px] max-lg:leading-[22px]", tone)}>
      {text}
    </span>
  );
}

/** A step's evidence, fetched when shown, then every 3 s while the step runs. */
function Evidence({ step, file }: { step: Step; file: string }) {
  const text = useJobFile(step.dir, file, step.state === "running").data;
  const shown = text ? evidenceText(step, text) : "";
  return (
    <div className="pt-1 pb-3">
      {!shown ? <p className="m-0 text-muted">No evidence yet.</p> : file.endsWith(".md") ? <Markdown text={shown} /> : <pre className={PRE}>{shown}</pre>}
    </div>
  );
}

/** Returns the job's newest dir, which holds its current state and end reason. */
function lastDirOf(job: Job) {
  const dirs = [...new Set([job.id, ...job.steps.flatMap((s) => (s.dir ? [s.dir] : []))])];
  return dirs[dirs.length - 1];
}

/** The log of the job's newest dir; for a stopped job, the stream sends the last 30 lines and ends. */
function useJobLog(job: Job) {
  const lastDir = lastDirOf(job);
  const last = useLogStream(job.started_at ? lastDir : null);
  // The reviewer streams to review.json, so a review or verify log has no agent text until a fix runs. Show the job agent's log.
  const base = useLogStream(job.started_at && lastDir !== job.id && !last.length ? job.id : null);
  const lines = last.length ? last : base;
  // Keep the last lines while the stream is empty, or the log header unmounts and loses the focus.
  const kept = useRef(lines);
  if (lines.length) kept.current = lines;
  return kept.current;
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

/** The phone's stage rows, joined by a dotted line that is dark below a done stage. The selected row shows its evidence under it. */
function PhonePipeline({ list, sel, onPick, merge }: { list: Stage[]; sel: string; onPick: (key: Stage["key"]) => void; merge: string }) {
  let dark = false;
  return (
    <ol className="m-0 flex list-none flex-col gap-1.5 p-0">
      {list.map((s, i) => {
        if (s.state !== "skip") dark = s.state === "done";
        return (
          <li key={s.key} className="relative">
            {i < list.length - 1 && <span aria-hidden="true" className={cn("absolute top-10 -bottom-3 left-6 border-l-2 border-dotted", dark ? "border-muted" : "border-line-strong")} />}
            <button
              type="button"
              aria-pressed={s.key === sel}
              onClick={() => onPick(s.key)}
              className={cn(
                "relative box-border grid w-full cursor-pointer grid-cols-[30px_minmax(0,1fr)_20px] items-center gap-x-2.5 rounded-[10px] border-0 bg-transparent px-2.5 py-2 text-left text-ink",
                s.key === sel && "shadow-[0_0_0_2px_var(--color-accent)]",
              )}
            >
              <span className={cn("box-border grid size-[30px] place-items-center rounded-[8px] border-[1.5px]", TILE[s.state])}>
                <Line name={s.key} />
              </span>
              <span className="flex min-w-0 flex-col">
                <span>
                  <span className="font-semibold">{s.name}</span> <span className="text-[13px]">{s.label || badgeWord(s.state)}</span>
                </span>
                <span className="text-[12px] leading-4 text-muted">{s.note}</span>
              </span>
              <Badge state={s.state} size={20} />
            </button>
            {s.key === sel && (
              <section aria-label="Stage" className="mt-1.5 ml-[50px]">
                <StageBody stage={s} merge={merge} />
              </section>
            )}
          </li>
        );
      })}
    </ol>
  );
}

/** The stage boxes, which share the article's width, joined by a dotted line that is dark up to the last done stage. */
function Pipeline({ list, sel, onPick }: { list: Stage[]; sel: string; onPick: (key: Stage["key"]) => void }) {
  let dark = false;
  return (
    <ol className="m-0 flex list-none items-stretch overflow-x-auto p-0.5">
      {list.map((s, i) => {
        if (s.state !== "skip") dark = s.state === "done";
        return (
          <li key={s.key} className="flex min-w-[96px] flex-1 items-center">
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

/** The evidence of each step in the stage; the merge stage shows the merge line in words, and the PR stage points to the PR text. */
function StageBody({ stage, merge }: { stage: Stage; merge: string }) {
  // When two steps share a section, show it once.
  const shown = stage.steps.flatMap((s) => {
    const file = evidenceFile(s);
    return file ? [{ s, file }] : [];
  }).filter((x, i, all) => all.findIndex((y) => y.s.dir === x.s.dir && y.file === x.file) === i);
  const fallback =
    stage.key === "merge" ? merge : stage.state === "skip" ? "Not in this job." : stage.key === "pr" && stage.label.startsWith("#") ? `PR ${stage.label}. Its text is below, under PR text.` : "No evidence yet.";
  return shown.length ? shown.map(({ s, file }) => <Evidence key={`${s.name}:${s.dir}:${s.state}`} step={s} file={file} />) : <p className="m-0 pt-1 pb-3 text-muted">{fallback}</p>;
}

/** The desk's selected stage: its name, label and note, then its evidence. */
function StageEvidence({ stage, merge }: { stage: Stage; merge: string }) {
  return (
    <section aria-label="Stage" className="flex flex-col gap-1.5">
      <div className="flex flex-wrap items-baseline gap-x-2.5 gap-y-1">
        <Chevron />
        <span className="font-semibold">{stage.label ? `${stage.name} · ${stage.label}` : stage.name}</span>
        <span className="text-muted">{stage.note || badgeWord(stage.state)}</span>
      </div>
      <div className="ml-6">
        <StageBody stage={stage} merge={merge} />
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
    <section aria-label="PR text" className="flex flex-col gap-3">
      <h2 className={H2}>PR text</h2>
      <div className="rounded-[10px] border border-line bg-white shadow-card">
        {fields.map((f, i) => (
          <p key={f.label} className={cn("m-0 grid grid-cols-[96px_minmax(0,1fr)] gap-x-3 px-4 py-[11px] max-lg:grid-cols-[72px_minmax(0,1fr)] max-lg:px-3.5", i > 0 && "border-t border-line")}>
            <strong className="font-mono text-label leading-[22px] font-semibold text-muted uppercase">{f.label}</strong>
            <span className="[overflow-wrap:anywhere]">{f.text}</span>
          </p>
        ))}
        {details && (
          <details className={cn(fields.length > 0 && "border-t border-line")}>
            <summary className="cursor-pointer px-4 py-[11px] text-muted max-lg:px-3.5 max-lg:py-3">Details</summary>
            <div className="px-4 pb-3.5 max-lg:px-3.5">
              <Markdown text={details} />
            </div>
          </details>
        )}
      </div>
    </section>
  );
}

/** One job, read-only, with its pipeline in the center. It fills the desk's main area. On a phone it is the job screen, with a back link and a vertical pipeline. */
export function JobView({ job, state, now, phone = false }: { job: Job; state: State; now: number; phone?: boolean }) {
  const note = useJobFile(job.archived ? lastDirOf(job) : null, "note").data; // an archived job's end reason
  const { stages: list, badge, focus } = stages(state, job, note);
  const [picked, setPicked] = useState<Stage["key"] | null>(null); // the clicked stage; null follows the job's focus stage
  const sel = list.find((s) => s.key === picked) ?? list.find((s) => s.key === focus)!; // if a poll removes the clicked box, select the focus box
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const pr = job.pr?.startsWith("http") ? job.pr : null;
  const link = job.link && /^https?:\/\//.test(job.link) ? job.link : null;
  const merge = mergeWords(state, job, now);
  const log = useJobLog(job);
  const [logOpen, setLogOpen] = useState(false);
  const focusStage = list.find((s) => s.key === focus)!;
  return (
    <div className="flex min-w-0 flex-1 flex-col bg-white max-lg:min-h-dvh">
      <div className="flex-none border-b border-line">
        <div className="mx-auto box-border flex w-full max-w-[1680px] items-center gap-2 px-12 text-[13px] text-muted lg:h-11 max-lg:px-[18px] max-lg:pt-4 max-lg:pb-3">
          {phone ? (
            // Back closes the job screen.
            <a
              href="#/"
              onClick={(e) => {
                e.preventDefault();
                history.back();
              }}
              className="inline-flex min-h-11 items-center pr-3 no-underline"
            >
              ‹ {repoName(job.repo)}
            </a>
          ) : (
            <>
              <span title={job.repo}>{repoName(job.repo)}</span>
              <span className="text-edge">/</span>
              <span className="min-w-0 truncate text-ink">{job.title}</span>
            </>
          )}
          <span className="ml-auto flex flex-none gap-4 lg:gap-2">
            {link && (
              <a href={link} target="_blank" rel="noreferrer" className={PATH_LINK}>
                Job page ↗
              </a>
            )}
            {pr && (
              <a href={pr} target="_blank" rel="noreferrer" className={PATH_LINK}>
                PR #{prNumber(pr)} ↗
              </a>
            )}
          </span>
        </div>
      </div>
      <article
        aria-label={job.title}
        className="mx-auto box-border flex w-full max-w-[1680px] flex-col gap-7 px-12 pt-7 pb-14 text-[15px] leading-6 max-lg:gap-3.5 max-lg:px-[18px] max-lg:pt-4 max-lg:pb-7 max-lg:text-[14px] max-lg:leading-5"
      >
        <div className="flex flex-col gap-4 max-lg:gap-3.5">
          <div className="flex items-center gap-4 max-lg:gap-3.5">
            <span className="relative grid size-12 flex-none place-items-center rounded-[12px] bg-soft max-lg:size-11">
              <Line name={focusStage.key} size={phone ? 22 : 24} width={1.8} />
              <Badge state={badge} size={18} className="absolute -right-[5px] -bottom-[5px]" />
            </span>
            <div className="flex min-w-0 items-center gap-4 max-lg:flex-wrap max-lg:gap-x-2.5 max-lg:gap-y-1">
              <h1 tabIndex={-1} className="m-0 min-w-0 text-[28px] leading-[34px] [overflow-wrap:anywhere] font-bold tracking-[-0.015em] outline-none max-lg:text-[20px] max-lg:leading-[26px]">
                {job.title}
              </h1>
              <Pill job={job} badge={badge} />
            </div>
          </div>
          {job.state === "queued" && <p className="m-0 text-muted">{queuedWords(state, job)}</p>}
          {needs.map((n) => (
            <aside key={n.id + n.kind} aria-label="Needs you" className="flex items-start gap-3 rounded-[10px] bg-soft px-4 py-3.5 max-lg:gap-2.5 max-lg:px-3.5 max-lg:py-3">
              <span className="grid size-7 flex-none place-items-center rounded-[8px] bg-ink font-bold text-white max-lg:size-6 max-lg:rounded-[7px] max-lg:text-[13px]" aria-hidden="true">
                ?
              </span>
              <span className="flex flex-col">
                <span className="font-semibold">{n.text}</span>
                {n.options.length > 0 && <span className="text-[14px] text-muted max-lg:text-[13px]">Options: {n.options.join(" · ")}</span>}
              </span>
            </aside>
          ))}
        </div>
        <section aria-label="Pipeline" className="flex flex-col gap-3 max-lg:gap-3.5">
          <h2 className={H2}>Pipeline</h2>
          {phone ? (
            <PhonePipeline list={list} sel={sel.key} onPick={setPicked} merge={merge} />
          ) : (
            <>
              <Pipeline list={list} sel={sel.key} onPick={setPicked} />
              <StageEvidence stage={sel} merge={merge} />
            </>
          )}
        </section>
        {log.length > 0 && (
          <section aria-label="Log" className="flex flex-col gap-2.5">
            <button
              type="button"
              aria-expanded={logOpen}
              onClick={() => setLogOpen(!logOpen)}
              className="flex cursor-pointer items-center gap-2 self-start border-0 bg-transparent p-0 text-left text-ink max-lg:min-h-11"
            >
              <Chevron closed={!logOpen} />
              <span className="text-[16px] leading-6 font-bold">{job.state === "running" ? "Live log" : "Log"}</span>
              {job.state === "running" && <span role="img" aria-label="live" className="box-border size-[9px] animate-pulse-dot rounded-full border-2 border-ink" />}
            </button>
            {logOpen && <pre className={cn(PRE, "rounded-[10px]")}>{log.join("\n")}</pre>}
          </section>
        )}
        {pr && <PrText job={job} />}
      </article>
    </div>
  );
}
