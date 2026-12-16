import { describe, expect, it } from "vitest";
import { categoryOf, fallbackEvaluate5, fullDeck } from "../src/omaha/index.js";

// Bekannte Häufigkeiten aller 2.598.960 Fünf-Karten-Hände
const EXPECTED = [1302540, 1098240, 123552, 54912, 10200, 5108, 3744, 624, 40];

describe("Ersatz-Bewerter gegen alle 5-Karten-Hände", () => {
  it("Kategorie-Häufigkeiten stimmen", () => {
    const d = fullDeck();
    const counts = new Array(9).fill(0);
    for (let a = 0; a < 48; a++) for (let b = a + 1; b < 49; b++) for (let c = b + 1; c < 50; c++)
      for (let e = c + 1; e < 51; e++) for (let f = e + 1; f < 52; f++)
        counts[categoryOf(fallbackEvaluate5([d[a], d[b], d[c], d[e], d[f]]))]++;
    expect(counts).toEqual(EXPECTED);
  }, 60000);
});
