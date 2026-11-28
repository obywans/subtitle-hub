export interface SearchQuery {
  /** Free text, usually the title. */
  query?: string;
  /** OpenSubtitles movie hash. */
  hash?: string;
  languages: string[];
  season?: number;
  episode?: number;
  year?: number;
}

export interface SearchResult {
  id: string;
  sourceId: string;
  language: string;
  release: string;
  fileName: string;
  downloads?: number;
  /** True when the hash matched the video exactly. */
  hashMatch?: boolean;
  fileId: number;
}

export interface SubtitleSource {
  id: string;
  name: string;
  requiresKey: boolean;
  search(q: SearchQuery): Promise<SearchResult[]>;
  /** Download one result. Returns the file name and text. */
  download(r: SearchResult): Promise<{ fileName: string; content: string }>;
}
