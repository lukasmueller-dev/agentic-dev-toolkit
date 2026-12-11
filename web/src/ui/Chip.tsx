import type { ActionProps } from "./Button";
import { cn } from "./cn";

const CHIP = "box-border inline-flex h-8 flex-none cursor-pointer items-center gap-2 rounded-sm border-0 bg-soft px-3 text-[13px] leading-4 font-medium text-ink no-underline hover:bg-hover max-lg:h-11";

/** A soft action in the bar: bg-soft, no border, 4 px corners, 32 px high, 13 px medium; hover bg-hover. With HREF it is a link. */
export function Chip(p: ActionProps) {
  if (p.href !== undefined) {
    const { icon, className, children, ...a } = p;
    return (
      <a {...a} className={cn(CHIP, className)}>
        {icon}
        {children}
      </a>
    );
  }
  const { icon, className, children, ...b } = p;
  return (
    <button type="button" {...b} className={cn(CHIP, className)}>
      {icon}
      {children}
    </button>
  );
}
