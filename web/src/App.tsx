import { useEffect, useState } from "react";
import { useQueueState } from "@/api";
import { JobView } from "@/components/JobView";
import { Phone } from "@/components/Phone";
import { Recurring } from "@/components/Recurring";
import { Settings } from "@/components/Settings";
import { Sidebar } from "@/components/Sidebar";
import { Summary } from "@/components/Summary";
import { cn } from "@/lib/utils";
import { babysitLink, openJob, type Filter } from "@/lib/view";

const PHONE = "(max-width: 1023px)";

/** True while the page is one column (a phone). */
function usePhone() {
  const [phone, setPhone] = useState(() => matchMedia(PHONE).matches);
  useEffect(() => {
    const m = matchMedia(PHONE);
    const on = () => setPhone(m.matches);
    m.addEventListener("change", on);
    return () => m.removeEventListener("change", on);
  }, []);
  return phone;
}

const TABS = [
  ["", "Home"],
  ["recurring", "Recurring"],
  ["settings", "Settings"],
] as const;

const tabOf = () => (location.hash.replace(/^#\/?/, "") === "recurring" ? "recurring" : location.hash.replace(/^#\/?/, "") === "settings" ? "settings" : "");

export function App() {
  const state = useQueueState();
  const phone = usePhone();
  const babysit = state.data && babysitLink(state.data.babysit, phone);
  const [tab, setTab] = useState(tabOf);
  const [picked, setPicked] = useState<string | null>(null);
  const [filter, setFilter] = useState<Filter>("open"); // here, so a tab change keeps it
  useEffect(() => {
    const on = () => setTab(tabOf());
    window.addEventListener("hashchange", on);
    return () => window.removeEventListener("hashchange", on);
  }, []);
  const n = state.data?.needs_you.length ?? 0;
  useEffect(() => {
    document.title = n ? `(${n}) vibe queue` : "vibe queue";
  }, [n]);

  const error = state.error && !state.data && (
    <p role="alert" className="m-0 text-danger">
      The queue state did not load: {state.error.message}
    </p>
  );
  const other = state.data && tab === "recurring" ? <Recurring rows={state.data.recurring} phone={phone} /> : state.data && tab === "settings" ? <Settings state={state.data} /> : null;

  const babysitA = babysit && (
    <a
      href={babysit.href}
      target={babysit.copy ? "_blank" : undefined}
      rel={babysit.copy ? "noreferrer" : undefined}
      onClick={babysit.copy ? () => void navigator.clipboard?.writeText(babysit.copy!).catch(() => {}) : undefined}
      title={babysit.copy ? "Copies the start prompt" : undefined}
      className="flex items-center gap-1.5 text-[12px] text-muted no-underline max-lg:min-h-11 lg:h-7 lg:gap-2 lg:rounded-[6px] lg:border lg:border-line-strong lg:bg-white lg:px-2.5 lg:font-semibold lg:text-ink lg:shadow-card lg:hover:border-edge lg:hover:text-ink"
    >
      {babysit.dot && (
        <span data-testid="babysit-dot" role="img" aria-label={babysit.dot} className={cn("size-[7px] rounded-full", babysit.dot === "unknown" ? "bg-edge" : "bg-ink", babysit.dot === "busy" && "animate-pulse-dot")} />
      )}
      {babysit.text}
    </a>
  );

  const current = state.data && (state.data.jobs.find((j) => j.id === picked) ?? openJob(state.data));
  // Pin the shown job across polls.
  const shown = current?.id;
  useEffect(() => {
    if (shown && shown !== picked) setPicked(shown);
  }, [shown, picked]);

  // Phone: the list or one job; Recurring and Settings open from the top bar icons and link back to the list.
  if (phone) {
    return (
      <div className="box-border pt-[env(safe-area-inset-top)] pr-[env(safe-area-inset-right)] pb-[env(safe-area-inset-bottom)] pl-[env(safe-area-inset-left)]">
        {error}
        {state.data && tab === "" && <Phone state={state.data} babysit={babysitA} updated={state.dataUpdatedAt} filter={filter} onFilter={setFilter} />}
        {other && (
          <main className="flex flex-col gap-4 px-5 pt-4 pb-10">
            <a href="#/" className="inline-flex min-h-11 items-center self-start pr-3 text-[13px] no-underline">
              ‹ vibe queue
            </a>
            {other}
          </main>
        )}
      </div>
    );
  }

  // Desk: the top bar, then Home (the job list and one job), Recurring or Settings.
  return (
    <div className="box-border flex h-dvh flex-col bg-white">
      <header className="flex h-12 flex-none items-center gap-6 border-b border-line bg-soft px-5">
        <a href="#/" className="text-[15px] font-bold text-ink no-underline hover:text-ink">
          vibe queue
        </a>
        <nav aria-label="Tabs" className="flex gap-1 self-stretch">
          {TABS.map(([key, name]) => (
            <a
              key={key}
              href={`#/${key}`}
              aria-current={tab === key ? "page" : undefined}
              className={cn("flex items-center border-b-2 border-transparent px-2.5 text-muted no-underline hover:text-ink", tab === key && "border-ink font-semibold text-ink")}
            >
              {name}
            </a>
          ))}
        </nav>
        {state.data?.paused && <span className="text-[12px] text-muted">Paused</span>}
        <span className="ml-auto">{babysitA}</span>
      </header>
      <div className="flex min-h-0 flex-1">
        {state.data && tab === "" && <Sidebar state={state.data} current={current?.id} onPick={setPicked} filter={filter} onFilter={setFilter} updated={state.dataUpdatedAt} />}
        <main className="flex min-w-0 flex-1 flex-col overflow-y-auto">
          {error && <div className="px-12 py-10">{error}</div>}
          {state.data && tab === "" && <Summary state={state.data} now={Date.now() / 1000} />}
          {state.data && tab === "" && current && <JobView key={current.id} job={current} state={state.data} now={Date.now() / 1000} />}
          {state.data && tab === "" && !current && <p className="m-0 p-12 text-muted">No job yet.</p>}
          {other && <div className="px-12 py-10">{other}</div>}
        </main>
      </div>
    </div>
  );
}
