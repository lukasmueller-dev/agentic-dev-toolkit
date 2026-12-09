import { cva, type VariantProps } from "class-variance-authority";
import type { ComponentProps } from "react";
import { cn } from "@/lib/utils";

const buttonVariants = cva(
  "inline-flex cursor-pointer items-center justify-center gap-2 rounded-sm font-semibold whitespace-nowrap disabled:cursor-default disabled:opacity-50",
  {
    variants: {
      variant: {
        default: "bg-accent text-white hover:bg-accent-text",
        dark: "bg-ink text-ground hover:bg-ink/90",
        outline: "border border-line-strong bg-ground text-ink hover:bg-soft",
        danger: "border border-line-strong bg-ground text-danger hover:bg-danger-soft",
        ghost: "text-muted hover:bg-hover hover:text-ink",
        segment: "font-medium text-muted hover:text-ink aria-pressed:bg-hover aria-pressed:font-semibold aria-pressed:text-ink",
      },
      size: {
        default: "h-9 px-3.5",
        sm: "h-8 px-3 text-[13px]",
        segment: "h-8 px-3",
      },
    },
    defaultVariants: { variant: "default", size: "default" },
  },
);

export function Button({
  className,
  variant,
  size,
  ...props
}: ComponentProps<"button"> & VariantProps<typeof buttonVariants>) {
  return <button className={cn(buttonVariants({ variant, size, className }))} {...props} />;
}
