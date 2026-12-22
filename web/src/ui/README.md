# UI kit

`index.ts` exports the parts of the agentic-dev page: `Bar`, `Tabs`, `Chip`, `Button`, `Segments`, `Sidebar`, `Row`, `RowGroup`, `Mark`, `Badge`, `EntityHeader`, `Overlay`, `OverlaySection`, `TabBar`, `Icon`, `cn`.
Phone parts: `usePhone()` is true up to 1023 px, the breakpoint of the `max-lg:` classes. A phone tab screen is a `PhonePage` that takes the `TabBar` as `tabBar` and puts it at the bottom. The screen starts with a `TitleRow`. A job screen starts with a `BackLink`. `Sidebar full` is the list at the page's full width.
`../theme.css` holds the tokens, the graph classes (`graph-ground`, `graph-link-*`, `graph-box*`, `graph-zoom`) and `section-label`.

- A kit file imports only `react` and `./` files. No prop has an app type.
- `cn` joins classes and does not merge them. Pass layout classes, not a second colour or size.

## Use it from another Vite app

`vite.config.ts`:

```ts
resolve: {
  alias: { "@agentic-dev/ui": "<toolkit>/web/src/ui" },
  dedupe: ["react"], // the kit's `react` import resolves to the app's copy
},
```

The app's CSS:

```css
@import "<toolkit>/web/src/theme.css"; /* Tailwind, the tokens, the base styles */
@source "<toolkit>/web/src/ui"; /* Tailwind writes the classes the kit uses */
```

Fonts: import `@fontsource/ibm-plex-sans` 400/600/700 and `@fontsource/ibm-plex-mono` 400/600, as `web/src/main.tsx` does.

## What breaks it

- Kit file imports a package other than `react` → the app cannot resolve it; `Row.test.tsx` fails on it.
- No `dedupe` → two copies of React; a hook throws "Invalid hook call".
- No `@source` line → the parts render with no style.
