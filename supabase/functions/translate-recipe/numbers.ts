// Numbers in a line of text, to check that a translation did not change a quantity.

const GLYPHS: Record<string, string> = { "½": "1/2", "¼": "1/4", "¾": "3/4", "⅓": "1/3", "⅔": "2/3" };

/** Sorted numbers of [text]: glyph fractions as `1/2`, decimal comma as dot. */
export function numbersOf(text: string): string[] {
  const found = text.match(/\d+(?:[.,]\d+)?\/\d+|\d+(?:[.,]\d+)?|[½¼¾⅓⅔]/g) ?? [];
  return found.map((n) => GLYPHS[n] ?? n.replace(",", ".")).sort();
}

export function sameNumbers(a: string, b: string): boolean {
  const x = numbersOf(a);
  const y = numbersOf(b);
  return x.length === y.length && x.every((n, i) => n === y[i]);
}
