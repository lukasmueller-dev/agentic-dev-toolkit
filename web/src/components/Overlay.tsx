import { useEffect, useRef, useState } from "react";
import { useJobFile, type Job } from "@/api";
import { Markdown } from "@/components/Markdown";
import { configLines } from "@/lib/view";

const H3 = "m-0 text-[14px] leading-[22px] font-bold";
const PANEL = "rounded-[10px] border border-line bg-ground px-5 pt-4 pb-[18px] text-quote max-lg:px-4 [&_.prose-entry>:first-child]:mt-0!";
// Ink with alpha: a ring, then the drop shadow.
const SHADOW = "lg:shadow-[0_0_0_1px_color-mix(in_srgb,var(--color-ink)_8%,transparent),0_24px_64px_-12px_color-mix(in_srgb,var(--color-ink)_35%,transparent)]";

/** The window's body: the job file, spec.md and prompt.md of the job's own dir, fetched when the window opens. */
function Body({ job }: { job: Job }) {
  const config = useJobFile(job.id, "job").data;
  const spec = useJobFile(job.id, "spec.md").data;
  const prompt = useJobFile(job.id, "prompt.md").data;
  return (
    <div className="flex min-h-0 flex-1 flex-col gap-6 overflow-y-auto px-5 pt-5 pb-6 max-lg:px-[18px]">
      {config && (
        <section aria-label="Config" className="flex flex-col gap-2.5">
          <h3 className={H3}>Config</h3>
          <dl className="m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-6 max-lg:gap-x-4">
            {configLines(config).map((l, i) => (
              <div key={i} className="contents">
                <dt className="font-mono text-label leading-[22px] font-semibold text-muted uppercase">{l.key}</dt>
                <dd className="m-0 min-w-0 font-mono text-[12px] leading-[22px] [overflow-wrap:anywhere]">{l.value}</dd>
              </div>
            ))}
          </dl>
        </section>
      )}
      {spec && (
        <section aria-label="Spec" className="flex flex-col gap-2.5">
          <h3 className={H3}>Spec</h3>
          <div className={PANEL}>
            <Markdown text={spec} />
          </div>
        </section>
      )}
      {prompt && (
        <section aria-label="Prompt" className="flex flex-col gap-2.5">
          <h3 className={H3}>Prompt</h3>
          <div className={PANEL}>
            <Markdown text={prompt} />
          </div>
        </section>
      )}
    </div>
  );
}

/** The "Config and prompt" button and its modal window. Esc, the Esc × button and a click on the backdrop close it; the focus goes back to the button. */
export function Overlay({ job }: { job: Job }) {
  const [open, setOpen] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null);
  const button = useRef<HTMLButtonElement>(null);
  const down = useRef<EventTarget | null>(null); // where the last press started
  useEffect(() => {
    if (open && !dialog.current!.open) dialog.current!.showModal();
  }, [open]);
  return (
    <div className="flex">
      <button
        ref={button}
        type="button"
        aria-haspopup="dialog"
        onClick={() => setOpen(true)}
        className="flex h-[30px] cursor-pointer items-center gap-2 rounded-[6px] border border-line-strong bg-white pr-3 pl-2.5 text-[12px] leading-4 font-semibold text-ink shadow-card hover:border-edge max-lg:min-h-11"
      >
        <svg width="14" height="14" viewBox="0 0 24 24" aria-hidden="true" className="flex-none">
          <path d="M14 4h6v6M20 4l-7 7M10 20H4v-6M4 20l7-7" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" />
        </svg>
        Config and prompt
      </button>
      <dialog
        ref={dialog}
        aria-label="Config and prompt"
        onClose={() => {
          setOpen(false);
          button.current?.focus();
        }}
        // The content fills the dialog, so a click that targets the dialog is on the backdrop.
        // A drag from the content to the backdrop also targets the dialog, so close only if the press started there too.
        onPointerDown={(e) => (down.current = e.target)}
        onClick={(e) => e.target === e.currentTarget && down.current === e.currentTarget && e.currentTarget.close()}
        className={`m-auto flex-col overflow-hidden border-0 bg-white p-0 text-[14px] leading-[22px] text-ink backdrop:bg-ink/32 open:flex lg:mt-[72px] lg:mb-auto lg:max-h-[calc(100dvh-144px)] lg:w-[760px] lg:max-w-[calc(100%-48px)] lg:rounded-[12px] max-lg:size-full max-lg:max-h-none max-lg:max-w-none ${SHADOW}`}
      >
        <header className="flex flex-none items-center gap-2.5 border-b border-line py-3 pr-3 pl-5 max-lg:pl-[18px]">
          <h2 className="m-0 flex-none text-[15px] leading-6 font-bold">Config and prompt</h2>
          <span className="min-w-0 truncate text-muted">{job.title}</span>
          <button
            type="button"
            aria-label="Close"
            onClick={() => dialog.current!.close()}
            className="ml-auto flex h-7 flex-none cursor-pointer items-center gap-1.5 rounded-[6px] border border-line-strong bg-white px-2 font-mono text-[11px] font-semibold text-muted hover:border-edge max-lg:min-h-11"
          >
            Esc
            <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden="true" className="flex-none">
              <path d="M6 6l12 12M18 6L6 18" fill="none" stroke="currentColor" strokeWidth={2.4} strokeLinecap="round" strokeLinejoin="round" />
            </svg>
          </button>
        </header>
        {open && <Body job={job} />}
      </dialog>
    </div>
  );
}
