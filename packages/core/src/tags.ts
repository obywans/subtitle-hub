/** Convert ASS override tags to HTML-like tags for i, b, u. Drop every other {...} block. */
export function assToHtml(text: string): string {
  return text
    .replace(/\{[^}]*\}/g, (blk) => {
      let out = "";
      for (const m of blk.matchAll(/\\([ibu])([01])(?![0-9])/g)) out += m[2] === "1" ? `<${m[1]}>` : `</${m[1]}>`;
      return out;
    })
    .replace(/\\h/g, " ");
}

/** Convert HTML-like i, b, u tags to ASS override tags. Other tags are removed. */
export function htmlToAss(text: string): string {
  return text
    .replace(/<([ibu])>/gi, (_, t) => `{\\${t.toLowerCase()}1}`)
    .replace(/<\/([ibu])>/gi, (_, t) => `{\\${t.toLowerCase()}0}`)
    .replace(/<(?!\/?[ibu]>)[^>]*>/gi, "");
}

/** Remove all tags: HTML-like, ASS blocks and VTT voice/timestamp tags. */
export function stripTags(text: string): string {
  return text.replace(/\{[^}]*\}/g, "").replace(/<[^>]*>/g, "");
}

const TAG = /(\{[^}]*\}|<[^>]*>)/g;
const ASS_ONLY = /(\{[^}]*\})/g;

/**
 * Prepare a cue text for a translation engine.
 * Tags at the start and end are cut off and put back later (this is the safe, common case).
 * Tags inside the text become placeholders like ⟦1⟧. With `html: true`, the HTML-like tags
 * (<i>, <b>, <u>) stay in the text for an engine that reads markup. ASS blocks are always protected.
 */
export function protectTags(text: string, o: { html?: boolean } = {}): { text: string; restore: (t: string) => string; count: number } {
  const kind = o.html ? ASS_ONLY : TAG;
  const one = o.html ? /^\s*\{[^}]*\}\s*/ : /^\s*(?:\{[^}]*\}|<[^>]*>)\s*/;
  const oneEnd = o.html ? /\s*\{[^}]*\}\s*$/ : /\s*(?:\{[^}]*\}|<[^>]*>)\s*$/;
  let body = text;
  let prefix = "";
  let suffix = "";
  for (let m = one.exec(body); m; m = one.exec(body)) { prefix += m[0]; body = body.slice(m[0].length); }
  for (let m = oneEnd.exec(body); m; m = oneEnd.exec(body)) { suffix = m[0] + suffix; body = body.slice(0, body.length - m[0].length); }
  const tags: string[] = [];
  const out = body.replace(kind, (t) => {
    tags.push(t);
    return `⟦${tags.length - 1}⟧`;
  });
  const restore = (t: string) => {
    let res = t.replace(/⟦\s*(\d+)\s*⟧/g, (_, i) => tags[Number(i)] ?? "");
    // The engine may drop a placeholder. Put missing opening and closing style tags back at the edges.
    const used = new Set([...t.matchAll(/⟦\s*(\d+)\s*⟧/g)].map((m) => Number(m[1])));
    tags.forEach((tag, i) => {
      if (used.has(i)) return;
      if (/^<[ibu]>$/i.test(tag)) res = tag + res;
      else if (/^<\/[ibu]>$/i.test(tag)) res = res + tag;
    });
    return prefix + res.trim() + suffix;
  };
  return { text: out.trim(), restore, count: tags.length };
}
