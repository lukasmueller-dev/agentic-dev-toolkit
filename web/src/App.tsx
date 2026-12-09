import { useEffect, useState } from "react";
import { useQueueState } from "@/api";
import { Home } from "@/components/Home";
import { Icon } from "@/components/Icon";
import { Recurring } from "@/components/Recurring";
import { Settings } from "@/components/Settings";
import { cn } from "@/lib/utils";
import { babysitLink } from "@/lib/view";

const TABS = [
  ["", "Home", "list"],
  ["recurring", "Recurring", "repeat"],
  ["settings", "Settings", "sliders"],
] as const;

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

const tabOf = () => (location.hash.replace(/^#\/?/, "") === "recurring" ? "recurring" : location.hash.replace(/^#\/?/, "") === "settings" ? "settings" : "");

export function App() {
  const state = useQueueState();
  const phone = usePhone();
  const babysit = state.data && babysitLink(state.data.babysit, phone);
  const [tab, setTab] = useState(tabOf);
  const [picked, setPicked] = useState<string | null>(null);
  useEffect(() => {
    const on = () => setTab(tabOf());
    window.addEventListener("hashchange", on);
    return () => window.removeEventListener("hashchange", on);
  }, []);
  const n = state.data?.needs_you.length ?? 0;
  useEffect(() => {
    document.title = n ? `(${n}) vibe queue` : "vibe queue";
  }, [n]);

  const main = (
    <main>
      {state.error && !state.data && (
        <p role="alert" className="m-0 text-danger">
          The queue state did not load: {state.error.message}
        </p>
      )}
      {state.data && tab === "" && <Home state={state.data} picked={picked} onPick={setPicked} phone={phone} />}
      {state.data && tab === "recurring" && <Recurring rows={state.data.recurring} phone={phone} />}
      {state.data && tab === "settings" && <Settings state={state.data} />}
    </main>
  );

  const babysitA = babysit && (
    <a
      href={babysit.href}
      target={babysit.copy ? "_blank" : undefined}
      rel={babysit.copy ? "noreferrer" : undefined}
      onClick={babysit.copy ? () => void navigator.clipboard?.writeText(babysit.copy!).catch(() => {}) : undefined}
      title={babysit.copy ? "Copies the start prompt" : undefined}
      className="flex items-center gap-2 max-lg:min-h-11 max-lg:text-[16px]"
    >
      {babysit.live !== undefined && (
        <span data-testid="babysit-dot" role="img" aria-label={babysit.live ? "live" : "not live"} className={cn("size-2 rounded-full", babysit.live ? "bg-pass" : "bg-edge")} />
      )}
      {babysit.text}
    </a>
  );

  if (phone) {
    return (
      <div className="box-border flex flex-col gap-4 pr-[max(20px,env(safe-area-inset-right))] pl-[max(20px,env(safe-area-inset-left))] pt-[max(12px,env(safe-area-inset-top))] pb-[calc(80px+env(safe-area-inset-bottom))]">
        {tab === "" && (
          <header className="flex items-end justify-between gap-4 pt-4">
            <h1 className="m-0 text-[32px] leading-[38px] font-semibold">Queue</h1>
            {state.data?.paused && <span className="self-center text-muted">Paused</span>}
            {babysitA}
          </header>
        )}
        {main}
        <nav aria-label="Tabs" className="fixed inset-x-0 bottom-0 z-10 flex justify-around border-t border-line bg-white pt-1.5 pr-[max(16px,env(safe-area-inset-right))] pb-[env(safe-area-inset-bottom)] pl-[max(16px,env(safe-area-inset-left))]">
          {TABS.map(([key, name, icon]) => (
            <a
              key={key}
              href={`#/${key}`}
              aria-current={tab === key ? "page" : undefined}
              className={cn("flex min-h-11 w-20 flex-col items-center gap-0.5 pb-1 text-[11px] leading-4 text-muted no-underline", tab === key && "font-semibold text-accent")}
            >
              <Icon name={icon} />
              {name}
            </a>
          ))}
        </nav>
      </div>
    );
  }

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
        <div className="ml-auto flex items-center gap-6">
          {state.data?.paused && <span className="text-muted">Paused</span>}
          {babysitA}
        </div>
      </header>
      {main}
    </div>
  );
}
