export type QuizCategory =
  | "regeln"
  | "handraenge"
  | "wahrscheinlichkeit"
  | "strategie"
  | "omaha"
  | "turnier"
  | "etikette";

export type Difficulty = 1 | 2 | 3;

export interface QuizQuestion {
  id: string;
  category: QuizCategory;
  difficulty: Difficulty;
  question: string;
  /** Karten, die zur Frage angezeigt werden (optional) */
  cards?: { label: string; cards: string[] }[];
  options: string[];
  correctIndex: number;
  explanation: string;
}
