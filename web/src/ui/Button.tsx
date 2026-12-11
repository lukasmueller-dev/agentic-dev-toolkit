import type { ComponentProps, ReactNode } from "react";
import { cn } from "./cn";

const BUTTON =
  "box-border inline-flex h-8 flex-none cursor-pointer items-center gap-1.5 rounded-sm border border-line-strong bg-ground px-3 text-[13px] leading-4 font-semibold text-ink no-underline hover:border-edge max-lg:h-11";

export type ActionProps = { icon?: ReactNode } & (({ href: string } & ComponentProps<"a">) | ({ href?: undefined } & ComponentProps<"button">));

/** A flat bg-ground button: 1 px line-strong border, 4 px corners, 13 px semibold, 32 px high, 44 px on a phone. With HREF it is a link. */
export function Button(p: ActionProps) {
  if (p.href !== undefined) {
    const { icon, className, children, ...a } = p;
    return (
      <a {...a} className={cn(BUTTON, className)}>
        {icon}
        {children}
      </a>
    );
  }
  const { icon, className, children, ...b } = p;
  return (
    <button type="button" {...b} className={cn(BUTTON, className)}>
      {icon}
      {children}
    </button>
  );
}
