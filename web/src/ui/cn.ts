export type ClassValue = string | number | null | false | undefined | ClassValue[] | Record<string, unknown>;

/** Joins the truthy class names, as clsx does. No merge: a part writes each utility once and picks a state class with a ternary. */
export function cn(...inputs: ClassValue[]): string {
  const out: string[] = [];
  for (const x of inputs) {
    if (!x && x !== 0) continue;
    if (Array.isArray(x)) out.push(cn(...x));
    else if (typeof x === "object") out.push(...Object.keys(x).filter((k) => x[k]));
    else out.push(String(x));
  }
  return out.filter(Boolean).join(" ");
}
