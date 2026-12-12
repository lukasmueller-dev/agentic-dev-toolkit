import { useEffect, useState } from "react";
import { useQueueState } from "@/api";
import { Home } from "@/components/Home";
import { JobList } from "@/components/JobList";
import { JobView } from "@/components/JobView";
import { Phone } from "@/components/Phone";
import { Recurring } from "@/components/Recurring";
import { Settings } from "@/components/Settings";
import { babysitLink, summary, type Filter } from "@/lib/view";
import { Bar, Chip, cn, Icon, PhonePage, TabBar, Tabs, TitleRow, usePhone } from "@/ui";

const TABS = [
  ["", "Home", "house"],
  ["recurring", "Recurring", "repeat"],
  ["settings", "Settings", "settings"],
] as const;

const tabOf = () => (location.hash.replace(/^#\/?/, "") === "recurring" ? "recurring" : location.hash.replace(/^#\/?/, "") === "settings" ? "settings" : "");

/** The four counts in one line: need you, running, waiting and merged today. Need you is a filled ink pill while it is above 0. A count above 0 is semibold. */
function Counts({ s, className }: { s: ReturnType<typeof summary>; className: string }) {
  const counts: [number, string][] = [[s.needs, "need you"], [s.run, "running"], [s.wait, "waiting"], [s.merged, "merged today"]];
  return (
    <ul aria-label="Summary" className={cn("m-0 flex list-none items-center text-[13px] text-muted", className)}>
      {counts.map(([n, label], i) => (
        <li key={label} className={cn(i === 0 && n > 0 && "rounded-sm bg-ink px-2 leading-6 text-ground")}>
          <span className={cn("tabular-nums", n > 0 && "font-semibold", n > 0 && i > 0 && "text-ink")}>{n}</span> {label}
        </li>
      ))}
    </ul>
  );
}

// From the Sidebar's edge to the job text: the article's 48 px padding, and half the space beside the article once it centers (1960 px = 280 + 1680).
const INSET = "calc(48px + max(0px, (100vw - 1960px) / 2))";

export function App() {
  const state = useQueueState();
  const phone = usePhone();
  const babysit = state.data && babysitLink(state.data.babysit, phone);
  const [tab, setTab] = useState(tabOf);
  const [picked, setPicked] = useState<string | null>(null); // the open job on the desk; null is Home with no job open
  const [hover, setHover] = useState<string | null>(null); // the job under the pointer or focus, in the list or on a Home mark
  const [filter, setFilter] = useState<Filter>("open"); // here, so a tab change keeps it
  useEffect(() => {
    const on = () => {
      setTab(tabOf());
      scrollTo(0, 0); // open a new tab at its top, because the phone's window scrolls
    };
    window.addEventListener("hashchange", on);
    return () => window.removeEventListener("hashchange", on);
  }, []);
  const n = state.data?.needs_you.length ?? 0;
  useEffect(() => {
    document.title = n ? `(${n}) agentic-dev` : "agentic-dev";
  }, [n]);

  const error = state.error && !state.data && (
    <p role="alert" className="m-0 text-danger">
      The queue state did not load: {state.error.message}
    </p>
  );
  const s = state.data && summary(state.data, Date.now() / 1000);
  const other =
    state.data && tab === "recurring" ? (
      <Recurring rows={state.data.recurring} phone={phone} next={s && (s.nextLabel ? `${s.nextLabel}: ${s.next}` : s.next)} />
    ) : state.data && tab === "settings" ? (
      <Settings state={state.data} phone={phone} />
    ) : null;

  const babysitChip = babysit && (
    <Chip
      href={babysit.href}
      target={babysit.copy ? "_blank" : undefined}
      rel={babysit.copy ? "noreferrer" : undefined}
      onClick={babysit.copy ? () => void navigator.clipboard?.writeText(babysit.copy!).catch(() => {}) : undefined}
      title={babysit.copy ? "Copies the start prompt" : undefined}
    >
      {babysit.dot && (
        <span data-testid="babysit-dot" role="img" aria-label={babysit.dot} className={cn("size-[7px] rounded-full", babysit.dot === "unknown" ? "bg-edge" : "bg-ink", babysit.dot === "busy" && "animate-pulse-dot")} />
      )}
      {babysit.text}
    </Chip>
  );
  const paused = state.data?.paused && <span className="text-[12px] text-muted">Paused</span>;

  const current = state.data?.jobs.find((j) => j.id === picked);
  // The page closes a job that is no longer in the queue state. The job stays closed if it comes back.
  useEffect(() => {
    if (state.data && picked && !current) setPicked(null);
  }, [state.data, picked, current]);
  const close = () => setPicked(null);
  // A poll can unmount the hovered mark or row, and React fires no leave event then. Clear the hover after a poll unless an element of that job still has the pointer or focus.
  useEffect(() => {
    const held = new Set([...document.querySelectorAll<HTMLElement>("[data-job]:is(:hover, :focus)")].map((e) => e.dataset.job));
    setHover((h) => (h && held.has(h) ? h : null));
  }, [state.data]);

  // Phone: the list, one job, Recurring or Settings, above the tab bar.
  if (phone) {
    // Home on a job screen goes back, as "‹ Home" does, because a link would keep the job's history entry.
    const home = (e: React.MouseEvent) => {
      if (!history.state?.job) return;
      e.preventDefault();
      history.back();
    };
    const top = s && (
      <div className="flex flex-col gap-1">
        <TitleRow
          title={<span className="font-mono">agentic-dev</span>}
          chips={
            <>
              {paused}
              {babysitChip}
            </>
          }
        />
        {/* flex-wrap keeps a screen under 360 px from scrolling sideways. */}
        <Counts s={s} className="flex-wrap gap-x-4 gap-y-1" />
      </div>
    );
    return (
      <PhonePage
        tabBar={<TabBar items={TABS.map(([key, label, icon]) => ({ key, label, href: `#/${key}`, icon: <Icon name={icon} size={22} />, current: tab === key, onClick: key === "" ? home : undefined }))} />}
      >
        {error && <div className="pt-4">{error}</div>}
        {state.data && tab === "" && <Phone state={state.data} top={top} updated={state.dataUpdatedAt} filter={filter} onFilter={setFilter} />}
        {other && <main className="flex flex-1 flex-col pb-10">{other}</main>}
      </PhonePage>
    );
  }

  // The desk shows the bar, then the Home, Recurring or Settings tab. The Home tab holds the job list and one job or all jobs.
  return (
    <div className="box-border flex h-dvh flex-col">
      <Bar
        inset={INSET}
        brand={
          <a href="#/" onClick={close} className="font-mono text-[14px] font-semibold text-ink no-underline">
            agentic-dev
          </a>
        }
        tabs={
          <Tabs
            items={TABS.map(([key, name]) => ({
              key,
              href: `#/${key}`,
              current: tab === key,
              onClick: key === "" ? close : undefined,
              label: (
                <>
                  {name}
                  {key === "recurring" && s?.nextTab && (
                    <span title={s.next} className="ml-1.5 text-[12px] font-normal text-muted tabular-nums">
                      {s.nextTab}
                    </span>
                  )}
                </>
              ),
            }))}
          />
        }
        middle={
          <>
            {paused && <span className="ml-4">{paused}</span>}
            {s && <Counts s={s} className="ml-auto gap-5 pl-6" />}
          </>
        }
        actions={babysitChip}
      />
      <div className="flex min-h-0 flex-1">
        {state.data && tab === "" && (
          <JobList
            state={state.data}
            current={current?.id}
            onPick={(id) => setPicked(id === picked ? null : id)}
            filter={filter}
            onFilter={setFilter}
            updated={state.dataUpdatedAt}
            hover={hover}
            onHover={setHover}
          />
        )}
        <main className="flex min-w-0 flex-1 flex-col overflow-y-auto">
          {error && <div className="px-12 py-10">{error}</div>}
          {state.data && tab === "" && current && <JobView key={current.id} job={current} state={state.data} now={Date.now() / 1000} onOpen={setPicked} />}
          {state.data && tab === "" && !current && (
            <Home
              state={state.data}
              now={Date.now() / 1000}
              hover={hover}
              onHover={setHover}
              onPick={(id) => {
                setHover(null); // the mark unmounts under the pointer, so its leave event never fires
                setPicked(id);
              }}
            />
          )}
          {other && <div className="px-12 py-10">{other}</div>}
        </main>
      </div>
    </div>
  );
}
