// @vitest-environment happy-dom
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { act } from "react";
import { createRoot } from "react-dom/client";
import { expect, it } from "vitest";
import { Row } from "./Row";

(globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;

it("a click on the current row folds and unfolds its children; a click on another row calls its onClick", () => {
  const el = document.body.appendChild(document.createElement("div"));
  const root = createRoot(el);
  const picked: string[] = [];
  act(() =>
    root.render(
      <>
        <Row mark={null} title="a" current onClick={() => picked.push("a")}>
          <span>child</span>
        </Row>
        <Row mark={null} title="b" onClick={() => picked.push("b")} />
      </>,
    ),
  );
  const [a, b] = el.querySelectorAll("button");
  const shown = () => el.textContent!.includes("child");
  expect(shown()).toBe(true);
  act(() => a.click());
  expect([shown(), a.getAttribute("aria-expanded")]).toEqual([false, "false"]);
  act(() => a.click());
  expect([shown(), a.getAttribute("aria-expanded")]).toEqual([true, "true"]);
  act(() => b.click());
  expect(picked).toEqual(["b"]);
  act(() => root.unmount());
});

it("the kit imports only react and its own files, so an app outside web/ can import it", () => {
  const dir = import.meta.dirname; // not new URL(): happy-dom's URL is not a file URL to node:fs
  const kit = readdirSync(dir).filter((f) => /\.tsx?$/.test(f) && !f.includes(".test."));
  const bad = kit.flatMap((f) => [...readFileSync(join(dir, f), "utf8").matchAll(/(?:from|import) "([^"]+)"/g)].map((m) => m[1]).filter((from) => from !== "react" && !from.startsWith("./")).map((from) => `${f}: ${from}`));
  expect(bad).toEqual([]);
});
