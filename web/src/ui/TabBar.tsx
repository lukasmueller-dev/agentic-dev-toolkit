import type { MouseEvent, ReactNode } from "react";
import { cn } from "./cn";

export type TabBarItem = { key: string; label: string; href: string; icon: ReactNode; current?: boolean; onClick?: (e: MouseEvent<HTMLAnchorElement>) => void };

/** The phone's tab bar at the bottom, 56 px with its border: an icon and a word per view. The current item is blue. Blue marks the selection, not a state. A spacer keeps the page's end above it. */
export function TabBar({ items, label = "Views" }: { items: TabBarItem[]; label?: string }) {
  return (
    <>
      <div aria-hidden="true" className="h-[calc(56px+env(safe-area-inset-bottom))] flex-none" />
      {/* data-tab-bar: theme.css pads the page's scroll, so a focused row does not hide under the bar. */}
      <nav data-tab-bar aria-label={label} className="fixed inset-x-0 bottom-0 z-30 box-border flex border-t border-line bg-ground pb-[env(safe-area-inset-bottom)]">
        {items.map((t) => (
          <a
            key={t.key}
            href={t.href}
            onClick={t.onClick}
            aria-current={t.current ? "page" : undefined}
            className={cn("flex h-[55px] flex-1 flex-col items-center justify-center gap-0.5 text-[11px] leading-[14px] font-medium no-underline", t.current ? "text-accent" : "text-muted")}
          >
            {t.icon}
            {t.label}
          </a>
        ))}
      </nav>
    </>
  );
}
