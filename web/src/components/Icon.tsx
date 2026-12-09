import type { Mark } from "@/lib/view";

// Lucide outline paths (ISC licence), drawn inline: no icon dependency.
const PATHS: Record<Mark | "list" | "repeat" | "sliders" | "close" | "fwd", string[]> = {
  help: ["M12 2a10 10 0 1 0 0 20a10 10 0 1 0 0-20", "M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3", "M12 17h.01"],
  x: ["M12 2a10 10 0 1 0 0 20a10 10 0 1 0 0-20", "m15 9-6 6", "m9 9 6 6"],
  spin: ["M21 12a9 9 0 1 1-6.219-8.56"],
  clock: ["M12 2a10 10 0 1 0 0 20a10 10 0 1 0 0-20", "M12 6v6l4 2"],
  dashed: [],
  check: ["M12 2a10 10 0 1 0 0 20a10 10 0 1 0 0-20", "m9 12 2 2 4-4"],
  list: ["M3 6h.01M3 12h.01M3 18h.01M8 6h13M8 12h13M8 18h13"],
  repeat: ["m17 2 4 4-4 4", "M3 11v-1a4 4 0 0 1 4-4h14", "m7 22-4-4 4-4", "M21 13v1a4 4 0 0 1-4 4H3"],
  sliders: ["M20 7h-9", "M14 17H5", "M17 14a3 3 0 1 0 0 6a3 3 0 1 0 0-6", "M7 4a3 3 0 1 0 0 6a3 3 0 1 0 0-6"],
  close: ["M18 6 6 18", "m6 6 12 12"],
  fwd: ["m9 18 6-6-6-6"],
};

/** A 24 px outline icon, 1.75 px stroke, in the text colour; hidden from screen readers. */
export function Icon({ name, size = 24, className }: { name: keyof typeof PATHS; size?: number; className?: string }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.75} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" className={className}>
      {name === "dashed" && <circle cx="12" cy="12" r="10" strokeDasharray="3.2 3.2" />}
      {PATHS[name].map((d) => (
        <path key={d} d={d} />
      ))}
    </svg>
  );
}
