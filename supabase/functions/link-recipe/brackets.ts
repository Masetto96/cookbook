// The import prompt writes a converted amount as "<metric> (<original>)". A
// small model sometimes adds the brackets when nothing was converted:
// "90 g (90 g)", "170 °C (170 °F)". A real conversion never gives the same
// number (1 cup → 240 ml, 350 °F → 180 °C), so a bracket right after an
// amount that repeats its number is dropped.

const NUMBER = String.raw`\d+(?:[.,]\d+)?`;
const UNIT = String.raw`(?:°\s*[CF]|°|kg|mg|g|cl|dl|ml|l|fl\.?\s*oz|oz|lbs?|cups?|tbsp|tsp|sticks?|F|C)(?![a-z])`;
const REPEATED = new RegExp(
  String.raw`(${NUMBER})(\s*${UNIT})\s*\(\s*(${NUMBER})\s*${UNIT}\s*\)`,
  "gi",
);

const value = (n: string) => Number(n.replace(",", "."));

/** [line] without brackets that only repeat the amount before them. */
export function dropRepeatedBrackets(line: string): string {
  return line.replace(
    REPEATED,
    (whole, amount: string, unit: string, inBrackets: string) =>
      value(amount) === value(inBrackets) ? amount + unit : whole,
  );
}
