import { useEffect, useLayoutEffect, useRef, useState } from "react";
import type { Job, State } from "@/api";
import { Icon } from "@/components/Icon";
import { JobPanel } from "@/components/JobPanel";
import { cn } from "@/lib/utils";
import { stateGroups, summaryLine, type PhoneRow, type Tone } from "@/lib/view";

export const TONE: Record<Tone, string> = { fail: "text-danger", run: "text-accent", pass: "text-pass", muted: "text-muted" };
const label = "m-0 font-mono text-label font-semibold text-muted uppercase";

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

/** The phone Home (the desk: Sidebar and JobView): the summary line, the open jobs by state, then a row that shows the finished jobs. */
export function Home({ state }: { state: State }) {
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
