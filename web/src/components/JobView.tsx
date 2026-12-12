import { useRef, useState } from "react";
import { useJobFile, useLogStream, type Job, type State, type Step } from "@/api";
import { ConfigWindow } from "@/components/ConfigWindow";
import { Graph } from "@/components/Graph";
import { Markdown } from "@/components/Markdown";
import { badgeWord, evidenceFiles, evidenceText, FIRST_CHECKS, jobOf, MARK, mergeWords, PILL, pillWord, prDir, prNumber, prParts, queuedWords, repoName, rowLine, sourceParts, stageIcon, stages, type Stage } from "@/lib/view";
import { Badge, Button, cn, EntityHeader, Icon, Mark } from "@/ui";

// A section head: a mono upper-case label.
const LABEL = "m-0 font-mono text-label font-semibold text-muted uppercase";
// The open graph box's log: smaller, and the box scrolls, not the log.
const PRE_BOX = "m-0 rounded-sm bg-soft px-2.5 py-2 font-mono text-[11px] leading-4 whitespace-pre-wrap text-ink";
const PRE = "m-0 max-h-72 overflow-y-auto rounded-sm bg-soft px-4 py-3.5 font-mono text-xs leading-[18px] whitespace-pre-wrap max-lg:px-3 max-lg:py-2.5 max-lg:text-[11px] max-lg:leading-4";

/** A step's evidence, fetched when shown, then every 3 s while the step runs. COMPACT: in the open graph box. */
function Evidence({ step, file, compact }: { step: Step; file: string; compact: boolean }) {
  const { data: text, isLoading } = useJobFile(step.dir, file, step.state === "running");
  const shown = text ? evidenceText(step, text) : "";
  // Hide a missing first-checks log. A repo with no gate, or a job with no check=, writes only one of the two.
  if (step.name === FIRST_CHECKS && text === null) return null;
  return (
    <div data-loading={isLoading || undefined} className={compact ? "[&+&]:mt-2" : "pt-1 pb-3"}>
      {!shown ? <p className="m-0 text-muted">No evidence yet.</p> : file.endsWith(".md") ? <Markdown text={shown} /> : <pre className={compact ? PRE_BOX : PRE}>{shown}</pre>}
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

// A stage tile: muted while queued or to do, dashed when not in this job.
const tile = (s: Stage) => (s.state === "skip" ? "border-dashed border-line-strong bg-ground text-edge" : ["wait", "todo"].includes(s.state) ? "border-line bg-soft text-muted" : "border-line bg-soft text-ink");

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
                "relative box-border grid w-full cursor-pointer grid-cols-[30px_minmax(0,1fr)_14px] items-center gap-x-2.5 rounded-sm border-0 bg-transparent px-2.5 py-2 text-left text-ink",
                s.key === sel && "shadow-[0_0_0_2px_var(--color-accent)]",
              )}
            >
              <span className={cn("box-border grid size-[30px] place-items-center rounded-sm border", tile(s))}>
                <Icon name={stageIcon(s.key)} />
              </span>
              <span className="flex min-w-0 flex-col">
                <span>
                  <span className="font-semibold">{s.name}</span> <span className="text-[13px]">{s.label || badgeWord(s.state)}</span>
                </span>
                <span className="text-[12px] leading-4 text-muted">{s.note}</span>
              </span>
              <Mark kind={MARK[s.state]} label={badgeWord(s.state)} size={14} />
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

/** The evidence of each step in the stage; the merge stage shows the merge line in words, and the PR stage points to the PR text. */
function StageBody({ stage, merge, compact = false }: { stage: Stage; merge: string; compact?: boolean }) {
  // When two steps share a section, show it once.
  const shown = stage.steps
    .flatMap((s) => evidenceFiles(s).map((file) => ({ s, file })))
    .filter((x, i, all) => all.findIndex((y) => y.s.dir === x.s.dir && y.file === x.file) === i);
  const fallback =
    stage.key === "merge" ? merge : stage.state === "skip" ? "Not in this job." : stage.key === "pr" && stage.label.startsWith("#") ? `PR ${stage.label}. Its text is below, under PR text.` : "No evidence yet.";
  return shown.length ? (
    shown.map(({ s, file }) => <Evidence key={`${s.name}:${s.dir}:${s.state}:${file}`} step={s} file={file} compact={compact} />)
  ) : (
    <p className={cn("m-0 text-muted", !compact && "pt-1 pb-3")}>{fallback}</p>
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
      <h2 className={LABEL}>PR text</h2>
      <div className="rounded-sm border border-line bg-white">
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
export function JobView({ job, state, now, onOpen, phone = false }: { job: Job; state: State; now: number; onOpen: (id: string) => void; phone?: boolean }) {
  const note = useJobFile(job.archived ? lastDirOf(job) : null, "note").data; // an archived job's end reason
  const { stages: list, badge, focus } = stages(state, job, note);
  const [picked, setPicked] = useState<Stage["key"] | null>(null); // the clicked stage; null follows the job's focus stage, "" is no open box
  const sel = picked === "" ? null : (list.find((s) => s.key === picked) ?? list.find((s) => s.key === focus)!); // if a poll removes the clicked box, open the focus box
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const notes = state.notes.filter((n) => jobOf(state, n.id)?.id === job.id);
  const pr = job.pr?.startsWith("http") ? job.pr : null;
  const merge = mergeWords(state, job, now);
  const source = sourceParts(state, job);
  const log = useJobLog(job);
  const [logOpen, setLogOpen] = useState(false);
  const [config, setConfig] = useState(false);
  const configButton = useRef<HTMLButtonElement>(null);
  return (
    <div className="flex min-w-0 flex-1 flex-col">
      {phone && (
        <div className="box-border flex flex-none items-center border-b border-line px-[18px] pt-2 pb-1 text-[13px]">
          {/* Back closes the job screen. */}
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
        </div>
      )}
      <article
        aria-label={job.title}
        className="mx-auto box-border flex w-full max-w-[1680px] flex-col gap-7 px-12 pt-7 pb-14 text-[15px] leading-6 max-lg:gap-5 max-lg:px-[18px] max-lg:pt-4 max-lg:pb-7 max-lg:text-[14px] max-lg:leading-5"
      >
        <div className="flex flex-col gap-4 max-lg:gap-3.5">
          <EntityHeader
            over={phone ? undefined : repoName(job.repo)}
            overTitle={job.repo}
            title={job.title}
            actions={
              <>
                <Button ref={configButton} aria-haspopup="dialog" onClick={() => setConfig(true)} icon={<Icon name="maximize-2" size={14} />}>
                  Config and prompt
                </Button>
                {pr && (
                  <Button href={pr} target="_blank" rel="noreferrer">
                    PR #{prNumber(pr)} ↗
                  </Button>
                )}
              </>
            }
            sub={
              source && (
                <span data-testid="source">
                  {source.map((p) =>
                    typeof p === "string" ? (
                      p
                    ) : "job" in p ? (
                      <a
                        key={p.job}
                        href="#/"
                        onClick={(e) => {
                          e.preventDefault();
                          onOpen(p.job);
                        }}
                      >
                        {p.text}
                      </a>
                    ) : (
                      <a key={p.href} href={p.href} target="_blank" rel="noreferrer">
                        {p.text}
                      </a>
                    ),
                  )}
                </span>
              )
            }
            badge={
              <Badge kind={PILL[badge]} data-testid="pill">
                {pillWord(job, badge)}
              </Badge>
            }
            facts={`${job.branch} · ${rowLine(state, job, now)}`}
          />
          <ConfigWindow job={job} open={config} onClose={() => setConfig(false)} opener={configButton} />
          {job.state === "queued" && <p className="m-0 text-muted">{queuedWords(state, job)}</p>}
          {needs.map((n) => (
            <aside key={n.id + n.kind} aria-label="Needs you" className="flex items-start gap-3 rounded-sm bg-soft px-4 py-3.5 max-lg:gap-2.5 max-lg:px-3.5 max-lg:py-3">
              <span className="grid size-7 flex-none place-items-center rounded-sm bg-ink font-bold text-ground max-lg:size-6 max-lg:text-[13px]" aria-hidden="true">
                ?
              </span>
              <span className="flex flex-col">
                <span className="font-semibold">{n.text}</span>
                {n.options.length > 0 && <span className="text-[14px] text-muted max-lg:text-[13px]">Options: {n.options.join(" · ")}</span>}
              </span>
            </aside>
          ))}
          {notes.map((n) => (
            <aside key={n.id} aria-label="Note" className="rounded-sm bg-soft px-4 py-3.5 max-lg:px-3.5 max-lg:py-3">
              {n.text}
            </aside>
          ))}
        </div>
        <section aria-label="Pipeline" className="flex flex-col gap-3">
          <h2 className={LABEL}>Pipeline</h2>
          {phone ? (
            <PhonePipeline list={list} sel={sel?.key ?? ""} onPick={(key) => setPicked(key === sel?.key ? "" : key)} merge={merge} />
          ) : (
            <Graph list={list} open={sel?.key ?? null} onToggle={(key) => setPicked(key === sel?.key ? "" : key)} body={(s) => <StageBody stage={s} merge={merge} compact />} />
          )}
        </section>
        {log.length > 0 && (
          <section aria-label="Log" className="flex flex-col gap-2.5">
            <button
              type="button"
              aria-expanded={logOpen}
              onClick={() => setLogOpen(!logOpen)}
              className="flex cursor-pointer items-center gap-2 self-start border-0 bg-transparent p-0 text-left text-muted hover:text-ink max-lg:min-h-11"
            >
              <Icon name={logOpen ? "chevron-down" : "chevron-right"} size={14} />
              <span className="font-mono text-label font-semibold uppercase">{job.state === "running" ? "Live log" : "Log"}</span>
              {job.state === "running" && <Mark kind="running" label="live" size={10} />}
            </button>
            {logOpen && <pre className={PRE}>{log.join("\n")}</pre>}
          </section>
        )}
        {pr && <PrText job={job} />}
      </article>
    </div>
  );
}
