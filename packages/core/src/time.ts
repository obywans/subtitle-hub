const pad = (n: number, w = 2) => String(n).padStart(w, "0");

/** Parse "HH:MM:SS,mmm", "HH:MM:SS.mmm" or "MM:SS.mmm" to milliseconds. Returns NaN if invalid. */
export function parseTime(s: string): number {
  const m = /^(?:(\d+):)?(\d{1,2}):(\d{1,2})(?:[.,](\d{1,3}))?$/.exec(s.trim());
  if (!m) return NaN;
  const ms = m[4] ? Number(m[4].padEnd(3, "0")) : 0;
  return ((Number(m[1] ?? 0) * 60 + Number(m[2])) * 60 + Number(m[3])) * 1000 + ms;
}

function parts(ms: number) {
  const t = Math.max(0, Math.round(ms));
  return { h: Math.floor(t / 3600000), m: Math.floor(t / 60000) % 60, s: Math.floor(t / 1000) % 60, ms: t % 1000 };
}

export function fmtSrt(ms: number): string {
  const p = parts(ms);
  return `${pad(p.h)}:${pad(p.m)}:${pad(p.s)},${pad(p.ms, 3)}`;
}
export function fmtVtt(ms: number): string {
  const p = parts(ms);
  return `${pad(p.h)}:${pad(p.m)}:${pad(p.s)}.${pad(p.ms, 3)}`;
}
export function fmtSbv(ms: number): string {
  const p = parts(ms);
  return `${p.h}:${pad(p.m)}:${pad(p.s)}.${pad(p.ms, 3)}`;
}
/** ASS time: H:MM:SS.cc (centiseconds). */
export function fmtAss(ms: number): string {
  const cs = Math.round(Math.max(0, ms) / 10);
  const p = parts(cs * 10);
  return `${p.h}:${pad(p.m)}:${pad(p.s)}.${pad(Math.floor(p.ms / 10))}`;
}
