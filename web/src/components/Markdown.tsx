import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";

/** Entry text as Markdown: no raw HTML, links open in a new tab, an image is a link (agent text loads no URL). */
export function Markdown({ text }: { text: string }) {
  return (
    <div className="prose-entry min-w-0 [overflow-wrap:anywhere]">
      <ReactMarkdown
        remarkPlugins={[remarkGfm]}
        components={{
          a: ({ node: _, ...props }) => <a {...props} target="_blank" rel="noreferrer" />,
          img: ({ src, alt }) => (
            <a href={typeof src === "string" ? src : undefined} target="_blank" rel="noreferrer">
              {alt || "image"}
            </a>
          ),
        }}
      >
        {text}
      </ReactMarkdown>
    </div>
  );
}
