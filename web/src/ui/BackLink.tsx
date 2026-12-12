import type { ComponentProps } from "react";
import { cn } from "./cn";
import { Icon } from "./Icon";

/** A back link: the chevron-left icon and a word, 16 px, accent colour, no line under it, 44 px high to tap. The `-ml-1.5` margin puts the chevron's stroke on the page's 20 px text edge. */
export function BackLink({ className, children, ...props }: ComponentProps<"a">) {
  return (
    <a {...props} className={cn("-ml-1.5 inline-flex min-h-11 items-center gap-0.5 self-start pr-3 text-[16px] leading-6 text-accent no-underline hover:text-accent-text", className)}>
      <Icon name="chevron-left" size={20} />
      {children}
    </a>
  );
}
