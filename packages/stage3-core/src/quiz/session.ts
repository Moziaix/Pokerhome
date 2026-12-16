import { STATIC_QUESTIONS } from "./questions.js";
import { generateOmahaWhatDoYouHave, generatePotOdds, generateWhoWins, seededRng } from "./generators.js";
import { Difficulty, QuizCategory, QuizQuestion } from "./types.js";

/**
 * Lernfortschritt per Leitner-Boxen (1–5): richtige Antwort -> Box hoch,
 * falsche -> Box 1. Niedrige Boxen werden öfter gezogen.
 */
export interface Progress {
  /** questionId -> Box 1..5 */
  boxes: Record<string, number>;
  totalAnswered: number;
  totalCorrect: number;
  bestStreak: number;
}

export function emptyProgress(): Progress {
  return { boxes: {}, totalAnswered: 0, totalCorrect: 0, bestStreak: 0 };
}

export interface QuizOptions {
  count: number;
  categories?: QuizCategory[];
  maxDifficulty?: Difficulty;
  /** Anteil generierter Fragen (0..1) */
  generatedShare?: number;
  seed: number;
}

export function buildQuiz(opts: QuizOptions, progress: Progress = emptyProgress()): QuizQuestion[] {
  const rng = seededRng(opts.seed);
  const maxD = opts.maxDifficulty ?? 3;
  const pool = STATIC_QUESTIONS.filter(
    (q) => q.difficulty <= maxD && (!opts.categories || opts.categories.includes(q.category)),
  );
  const genCount = Math.round(opts.count * (opts.generatedShare ?? 0.3));
  const staticCount = Math.min(pool.length, opts.count - genCount);

  // gewichtete Ziehung ohne Zurücklegen: Gewicht = 6 - Box
  const weighted = pool.map((q) => ({ q, w: 6 - (progress.boxes[q.id] ?? 1) }));
  const picked: QuizQuestion[] = [];
  while (picked.length < staticCount && weighted.length) {
    const total = weighted.reduce((s, x) => s + x.w, 0);
    let r = rng() * total;
    let i = 0;
    while (r >= weighted[i].w) r -= weighted[i++].w;
    picked.push(weighted[i].q);
    weighted.splice(i, 1);
  }

  const generators: ((s: number) => QuizQuestion)[] = [];
  const allow = (c: QuizCategory) => !opts.categories || opts.categories.includes(c);
  if (allow("handraenge")) generators.push(generateWhoWins);
  if (allow("strategie")) generators.push(generatePotOdds);
  if (allow("omaha") && maxD >= 3) generators.push(generateOmahaWhatDoYouHave);
  for (let i = 0; generators.length && picked.length < opts.count; i++) {
    const g = generators[i % generators.length];
    picked.push(g(Math.floor(rng() * 1e9)));
  }

  // mischen
  for (let i = picked.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [picked[i], picked[j]] = [picked[j], picked[i]];
  }
  return picked;
}

export interface AnswerResult {
  correct: boolean;
  points: number;
  streak: number;
}

/** Laufende Quiz-Runde mit Punkten (Schwierigkeit × 10, Zeitbonus, Serienbonus). */
export class QuizRun {
  private index = 0;
  private streak = 0;
  score = 0;
  correctCount = 0;
  readonly answers: { questionId: string; chosen: number; correct: boolean }[] = [];

  constructor(readonly questions: QuizQuestion[], private progress: Progress = emptyProgress()) {}

  get current(): QuizQuestion | undefined {
    return this.questions[this.index];
  }

  get finished(): boolean {
    return this.index >= this.questions.length;
  }

  /** @param secondsTaken für Zeitbonus (max. 5 Punkte bei < 5 s, 0 ab 20 s) */
  answer(chosen: number, secondsTaken = 20): AnswerResult {
    const q = this.current;
    if (!q) throw new Error("Quiz ist beendet");
    const correct = chosen === q.correctIndex;
    let points = 0;
    if (correct) {
      this.streak++;
      this.correctCount++;
      const timeBonus = Math.max(0, Math.min(5, Math.round((20 - secondsTaken) / 3)));
      const streakBonus = Math.min(10, (this.streak - 1) * 2);
      points = q.difficulty * 10 + timeBonus + streakBonus;
    } else {
      this.streak = 0;
    }
    this.score += points;
    this.answers.push({ questionId: q.id, chosen, correct });
    this.updateProgress(q.id, correct);
    this.index++;
    return { correct, points, streak: this.streak };
  }

  private updateProgress(id: string, correct: boolean) {
    const p = this.progress;
    p.totalAnswered++;
    if (correct) p.totalCorrect++;
    p.bestStreak = Math.max(p.bestStreak, this.streak);
    // generierte Fragen haben keine feste ID-Box
    if (id.startsWith("gen-")) return;
    const box = p.boxes[id] ?? 1;
    p.boxes[id] = correct ? Math.min(5, box + 1) : 1;
  }

  getProgress(): Progress {
    return this.progress;
  }
}
