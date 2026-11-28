// Small stop-word detector. It is a heuristic: short or mixed text can fail.
const WORDS: Record<string, string> = {
  en: "the and you that for with this have not are was but what your they his her from will would there been just can all out about",
  es: "que los las una por con para esto como pero más está este muy ese son hay yo tú sí del al se lo le no te mi ya cuando todo bien",
  fr: "que les des une pour avec pas vous est dans qui sur nous mais tout ça cette je tu il elle ils très être fait comme bien aux",
  de: "der die das und ist nicht ich sie ein eine mit für auf den dem zu es wir was aber auch wie noch von nur wenn dass",
  it: "che non il la di un una per con sono hai questo come ma più lo gli le mi ti si del della anche tutto bene quando",
  pt: "que não os as uma para com isso como mas mais está muito ele ela são você eu tu do da em um se te já tudo bem quando",
  ro: "că nu și în ce de la un o pe cu este sunt am ai mai dar pentru vă ne se mi te el ea nu-i foarte tot bine când",
  nl: "de het een en van ik je dat niet is op te zijn met voor maar ook er als dit wat nog hij ze wel we",
};
const SETS = Object.fromEntries(Object.entries(WORDS).map(([k, v]) => [k, new Set(v.split(" "))]));
const SCRIPTS: [string, RegExp][] = [
  ["ru", /\p{Script=Cyrillic}/gu], ["ar", /\p{Script=Arabic}/gu], ["he", /\p{Script=Hebrew}/gu], ["el", /\p{Script=Greek}/gu],
  ["ja", /[\p{Script=Hiragana}\p{Script=Katakana}]/gu], ["zh", /\p{Script=Han}/gu], ["ko", /\p{Script=Hangul}/gu],
  ["th", /\p{Script=Thai}/gu], ["hi", /\p{Script=Devanagari}/gu],
];

/** Returns an ISO 639-1 code and a score from 0 to 1, or null when there is no evidence. */
export function detectLanguage(text: string): { lang: string; score: number } | null {
  const plain = text.replace(/\{[^}]*\}|<[^>]*>/g, " ");
  const letters = plain.replace(/[^\p{L}]/gu, "");
  if (letters.length < 10) return null;
  for (const [lang, re] of SCRIPTS) if ((letters.match(re) ?? []).length / letters.length > 0.4) return { lang, score: 1 };
  const words = plain.toLowerCase().match(/[\p{L}'-]+/gu) ?? [];
  if (words.length < 3) return null;
  const scores = Object.entries(SETS).map(([lang, set]) => [lang, words.filter((w) => set.has(w)).length / words.length] as const);
  scores.sort((a, b) => b[1] - a[1]);
  return scores[0][1] > 0.04 ? { lang: scores[0][0], score: Math.min(1, scores[0][1] * 4) } : null;
}
