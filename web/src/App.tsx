import { useEffect, useRef, useState } from "react";
import { sendSeen, useLogin, useQueueState } from "@/api";
import { Action } from "@/components/Action";
import { Home } from "@/components/Home";
import { Recurring } from "@/components/Recurring";
import { Settings } from "@/components/Settings";
import { cn } from "@/lib/utils";

const TABS = [
  ["", "Home"],
  ["recurring", "Recurring"],
  ["settings", "Settings"],
] as const;

const tabOf = () => (location.hash.replace(/^#\/?/, "") === "recurring" ? "recurring" : location.hash.replace(/^#\/?/, "") === "settings" ? "settings" : "");

export function App() {
  const state = useQueueState();
  const login = useLogin();
  const [tab, setTab] = useState(tabOf);
  const [picked, setPicked] = useState<string | null>(null);
  // The last visit read at load holds for the whole visit; seen goes out after that read and when the tab hides.
  const lastVisit = useRef<number | null | undefined>(undefined);
  if (state.data && lastVisit.current === undefined) lastVisit.current = state.data.last_visit;
  const loaded = state.data !== undefined;
  useEffect(() => {
    if (!loaded) return;
    void sendSeen();
    const hide = () => document.visibilityState === "hidden" && void sendSeen();
    document.addEventListener("visibilitychange", hide);
    return () => document.removeEventListener("visibilitychange", hide);
  }, [loaded]);
  useEffect(() => {
    const on = () => setTab(tabOf());
    window.addEventListener("hashchange", on);
    return () => window.removeEventListener("hashchange", on);
  }, []);
  const n = state.data?.needs_you.length ?? 0;
  useEffect(() => {
    document.title = n ? `(${n}) vibe queue` : "vibe queue";
  }, [n]);

  return (
    <div className="mx-auto box-border flex max-w-[1440px] flex-col gap-10 px-5 py-6 lg:px-10">
      <header className="flex flex-wrap items-center gap-x-8 gap-y-3">
        <span className="font-mono text-[15px] font-semibold">vibe queue</span>
        <nav aria-label="Tabs" className="flex gap-1">
          {TABS.map(([key, name]) => (
            <a
              key={key}
              href={`#/${key}`}
              aria-current={tab === key ? "page" : undefined}
              className={cn("rounded-sm px-3 py-1 text-muted no-underline hover:bg-hover hover:text-ink", tab === key && "bg-hover font-semibold text-ink")}
            >
              {name}
            </a>
          ))}
        </nav>
        <span className="ml-auto">
          {login &&
            state.data &&
            (state.data.paused ? (
              <Action verb="resume" body={{}}>
                Resume
              </Action>
            ) : (
              <Action verb="pause" body={{}}>
                Pause
              </Action>
            ))}
        </span>
      </header>
      <main>
        {state.error && !state.data && (
          <p role="alert" className="m-0 text-danger">
            The queue state did not load: {state.error.message}
          </p>
        )}
        {state.data && tab === "" && <Home state={state.data} lastVisit={lastVisit.current ?? null} login={login} picked={picked} onPick={setPicked} />}
        {state.data && tab === "recurring" && <Recurring rows={state.data.recurring} login={login} />}
        {state.data && tab === "settings" && <Settings state={state.data} login={login} />}
      </main>
    </div>
  );
}
