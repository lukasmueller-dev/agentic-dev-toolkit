import type { MouseEvent, ReactNode } from "react";
import { cn } from "./cn";

export type Tab = { key: string; label: ReactNode; href: string; current?: boolean; onClick?: (e: MouseEvent<HTMLAnchorElement>) => void };

/** Grey pills like Segments, 36 px high with 4 px corners. The current tab is bg-hover and semibold. */
export function Tabs({ items, label = "Tabs" }: { items: Tab[]; label?: string }) {
  return (
    <nav aria-label={label} className="flex flex-none items-center gap-1">
      {items.map((t) => (
        <a
          key={t.key}
          href={t.href}
          onClick={t.onClick}
          aria-current={t.current ? "page" : undefined}
          className={cn("flex h-9 items-center rounded-sm px-3 text-[14px] no-underline", t.current ? "bg-hover font-semibold text-ink" : "text-muted hover:bg-soft hover:text-ink")}
        >
          {t.label}
        </a>
      ))}
    </nav>
  );
}
