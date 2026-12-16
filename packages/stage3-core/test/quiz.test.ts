import { describe, expect, it } from "vitest";
import { buildQuiz, emptyProgress, generateOmahaWhatDoYouHave, generatePotOdds, generateWhoWins, QuizRun, STATIC_QUESTIONS } from "../src/quiz/index.js";

describe("Quiz-Inhalte", () => {
  it("IDs eindeutig, Antwortindex gültig", () => {
    const ids = new Set(STATIC_QUESTIONS.map((q) => q.id));
    expect(ids.size).toBe(STATIC_QUESTIONS.length);
    for (const q of STATIC_QUESTIONS) {
      expect(q.correctIndex).toBeGreaterThanOrEqual(0);
      expect(q.correctIndex).toBeLessThan(q.options.length);
      expect(q.explanation.length).toBeGreaterThan(10);
    }
  });
  it("generierte Fragen sind reproduzierbar und gültig", () => {
    for (let s = 0; s < 200; s++) {
      for (const g of [generateWhoWins, generatePotOdds, generateOmahaWhatDoYouHave]) {
        const q = g(s);
        expect(g(s)).toEqual(q);
        expect(q.correctIndex).toBeGreaterThanOrEqual(0);
        expect(new Set(q.options).size).toBe(q.options.length);
      }
    }
  });
});

describe("Quiz-Runde", () => {
  it("baut Quiz mit gewünschter Länge und Kategorie", () => {
    const qs = buildQuiz({ count: 10, seed: 42, categories: ["omaha"] });
    expect(qs).toHaveLength(10);
    expect(qs.every((q) => q.category === "omaha")).toBe(true);
  });
  it("Punkte, Serie und Leitner-Boxen", () => {
    const qs = buildQuiz({ count: 3, seed: 1, generatedShare: 0 });
    const run = new QuizRun(qs, emptyProgress());
    const r1 = run.answer(qs[0].correctIndex, 2);
    const r2 = run.answer(qs[1].correctIndex, 2);
    const r3 = run.answer((qs[2].correctIndex + 1) % qs[2].options.length);
    expect(r1.correct && r2.correct && !r3.correct).toBe(true);
    expect(r2.points).toBe(qs[1].difficulty * 10 + 5 + 2);
    expect(run.finished).toBe(true);
    const p = run.getProgress();
    expect(p.boxes[qs[0].id]).toBe(2);
    expect(p.boxes[qs[2].id]).toBe(1);
    expect(p.bestStreak).toBe(2);
  });
  it("gelernte Fragen werden seltener gezogen", () => {
    const progress = emptyProgress();
    for (const q of STATIC_QUESTIONS.slice(0, 15)) progress.boxes[q.id] = 5;
    let learned = 0;
    for (let s = 0; s < 50; s++) {
      const qs = buildQuiz({ count: 10, seed: s, generatedShare: 0 }, progress);
      learned += qs.filter((q) => progress.boxes[q.id] === 5).length;
    }
    expect(learned / 500).toBeLessThan(0.3);
  });
});
