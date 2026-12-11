import type { RefObject } from "react";
import { useJobFile, type Job } from "@/api";
import { Markdown } from "@/components/Markdown";
import { configLines } from "@/lib/view";
import { Overlay, OverlaySection } from "@/ui";

const PANEL = "rounded-sm border border-line bg-ground px-5 pt-4 pb-[18px] text-quote max-lg:px-4 [&_.prose-entry>:first-child]:mt-0!";

/** The window's sections: the job file, spec.md and prompt.md of the job's own dir, fetched when the window opens. */
function Sections({ job }: { job: Job }) {
  const config = useJobFile(job.id, "job").data;
  const spec = useJobFile(job.id, "spec.md").data;
  const prompt = useJobFile(job.id, "prompt.md").data;
  return (
    <>
      {config && (
        <OverlaySection title="Config">
          <dl className="m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-6 max-lg:gap-x-4">
            {configLines(config).map((l, i) => (
              <div key={i} className="contents">
                <dt className="font-mono text-label leading-[22px] font-semibold text-muted uppercase">{l.key}</dt>
                <dd className="m-0 min-w-0 font-mono text-[12px] leading-[22px] [overflow-wrap:anywhere]">{l.value}</dd>
              </div>
            ))}
          </dl>
        </OverlaySection>
      )}
      {spec && (
        <OverlaySection title="Spec">
          <div className={PANEL}>
            <Markdown text={spec} />
          </div>
        </OverlaySection>
      )}
      {prompt && (
        <OverlaySection title="Prompt">
          <div className={PANEL}>
            <Markdown text={prompt} />
          </div>
        </OverlaySection>
      )}
    </>
  );
}

/** The "Config and prompt" window of a job. OPENER gets the focus when it closes. */
export function ConfigWindow({ job, open, onClose, opener }: { job: Job; open: boolean; onClose: () => void; opener: RefObject<HTMLElement | null> }) {
  return (
    <Overlay title="Config and prompt" sub={job.title} open={open} onClose={onClose} opener={opener}>
      <Sections job={job} />
    </Overlay>
  );
}
