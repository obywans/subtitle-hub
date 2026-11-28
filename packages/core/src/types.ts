export type Format = "srt" | "vtt" | "ass" | "ssa" | "sub" | "sbv";
export const FORMATS: Format[] = ["srt", "vtt", "ass", "ssa", "sub", "sbv"];

/** One subtitle. Times are in milliseconds. */
export interface Cue {
  start: number;
  end: number;
  /** Text with "\n" between lines. Basic tags (<i>, <b>, <u>) stay as HTML-like tags. */
  text: string;
  /** Format-specific data kept for a round trip (ASS fields, VTT settings, VTT id). */
  meta?: Record<string, string>;
}

export interface Subtitle {
  format: Format;
  cues: Cue[];
  /** Raw header block (ASS/SSA "Script Info" and "Styles") kept for a round trip. */
  header?: string;
  /** Frames per second. Used only by MicroDVD (sub). */
  fps?: number;
}

export interface Issue {
  index: number;
  kind: "overlap" | "negative-duration" | "zero-duration" | "empty-text" | "out-of-order" | "long-line" | "too-fast";
  message: string;
}
