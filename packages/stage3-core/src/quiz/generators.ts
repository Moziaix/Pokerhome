import { combinations, fullDeck } from "../omaha/cards.js";
import { categoryOf, evaluate5, HandCategory } from "../omaha/evaluator.js";
import { bestOmahaHand } from "../omaha/omaha.js";
import { QuizQuestion } from "./types.js";

export const CATEGORY_NAMES: Record<HandCategory, string> = {
  [HandCategory.HighCard]: "Höchste Karte",
  [HandCategory.Pair]: "Ein Paar",
  [HandCategory.TwoPair]: "Zwei Paare",
  [HandCategory.Trips]: "Drilling",
  [HandCategory.Straight]: "Straße",
  [HandCategory.Flush]: "Flush",
  [HandCategory.FullHouse]: "Full House",
  [HandCategory.Quads]: "Vierling",
  [HandCategory.StraightFlush]: "Straight Flush",
};

/** Einfacher, seedbarer Zufallsgenerator (mulberry32), damit Fragen reproduzierbar sind. */
export function seededRng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function shuffled<T>(arr: T[], rng: () => number): T[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

function bestHoldem(hole: string[], board: string[]): number {
  let best = -1;
  for (const c of combinations([...hole, ...board], 5)) best = Math.max(best, evaluate5(c));
  return best;
}

/** "Wer gewinnt?" – zwei Hold'em-Hände, volles Board. */
export function generateWhoWins(seed: number): QuizQuestion {
  const rng = seededRng(seed);
  for (;;) {
    const deck = shuffled(fullDeck(), rng);
    const a = deck.slice(0, 2), b = deck.slice(2, 4), board = deck.slice(4, 9);
    const sa = bestHoldem(a, board), sb = bestHoldem(b, board);
    const correctIndex = sa > sb ? 0 : sb > sa ? 1 : 2;
    const winnerScore = Math.max(sa, sb);
    return {
      id: `gen-who-${seed}`,
      category: "handraenge",
      difficulty: 2,
      question: "Welche Hand gewinnt?",
      cards: [{ label: "Spieler A", cards: a }, { label: "Spieler B", cards: b }, { label: "Board", cards: board }],
      options: ["Spieler A", "Spieler B", "Split Pot"],
      correctIndex,
      explanation:
        correctIndex === 2
          ? `Beide haben dieselbe beste Hand (${CATEGORY_NAMES[categoryOf(winnerScore)]}).`
          : `Spieler ${correctIndex === 0 ? "A" : "B"} gewinnt mit ${CATEGORY_NAMES[categoryOf(winnerScore)]}` +
            ` gegen ${CATEGORY_NAMES[categoryOf(Math.min(sa, sb))]}.`,
    };
  }
}

/** "Was hast du?" – Omaha-Hand benennen (übt die 2+3-Regel). */
export function generateOmahaWhatDoYouHave(seed: number): QuizQuestion {
  const rng = seededRng(seed);
  const deck = shuffled(fullDeck(), rng);
  const hole = deck.slice(0, 4), board = deck.slice(4, 9);
  const best = bestOmahaHand(hole, board);
  const correct = categoryOf(best.score);
  const wrong = shuffled(
    (Object.keys(CATEGORY_NAMES).map(Number) as HandCategory[]).filter((c) => c !== correct),
    rng,
  ).slice(0, 3);
  const opts = shuffled([correct, ...wrong], rng);
  return {
    id: `gen-omaha-${seed}`,
    category: "omaha",
    difficulty: 3,
    question: "Omaha: Was ist deine beste Hand?",
    cards: [{ label: "Hand", cards: hole }, { label: "Board", cards: board }],
    options: opts.map((c) => CATEGORY_NAMES[c]),
    correctIndex: opts.indexOf(correct),
    explanation: `${CATEGORY_NAMES[correct]} mit ${best.hand.join(" ")} (genau 2 Handkarten + 3 vom Board).`,
  };
}

/** Pot Odds: "Welche Gewinnchance brauchst du mindestens für einen Call?" */
export function generatePotOdds(seed: number): QuizQuestion {
  const rng = seededRng(seed);
  const pots = [40, 60, 80, 100, 120, 150, 200, 300];
  const fractions = [0.25, 1 / 3, 0.5, 2 / 3, 0.75, 1];
  const pot = pots[Math.floor(rng() * pots.length)];
  const bet = Math.round(pot * fractions[Math.floor(rng() * fractions.length)]);
  const need = Math.round((bet / (pot + 2 * bet)) * 100);
  const candidates = new Set<number>([need]);
  for (const d of [-10, 8, 15, -17, 20, 5]) {
    if (candidates.size >= 4) break;
    const v = need + d;
    if (v > 0 && v < 100) candidates.add(v);
  }
  const opts = shuffled([...candidates], rng);
  return {
    id: `gen-potodds-${seed}`,
    category: "strategie",
    difficulty: 2,
    question: `Im Pot liegen ${pot}. Dein Gegner setzt ${bet}. Wie viel Gewinnchance brauchst du mindestens, damit sich ein Call lohnt?`,
    options: opts.map((v) => `${v} %`),
    correctIndex: opts.indexOf(need),
    explanation: `Du zahlst ${bet}, um ${pot + 2 * bet} zu gewinnen: ${bet} / ${pot + 2 * bet} ≈ ${need} %.`,
  };
}
