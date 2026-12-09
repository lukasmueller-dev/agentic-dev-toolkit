import { clsx, type ClassValue } from "clsx";
import { extendTailwindMerge } from "tailwind-merge";

// text-label is a font size of theme.css: else twMerge drops it beside a text colour.
const twMerge = extendTailwindMerge({ extend: { classGroups: { "font-size": [{ text: ["label"] }] } } });

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}
