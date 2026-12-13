import { type DocumentSnapshot, Timestamp } from "firebase-admin/firestore";

export interface Achievement {
  id: string;
  level: number;
}

/** A leaderboard document as the clients see it: plain JSON, `date` as an ISO-8601 string. */
export interface Entry {
  id: string;
  name: string;
  score: number;
  year: number;
  month: number;
  month_reached: number;
  rocks_destroyed: number;
  drops_collected: number;
  revives: number;
  max_health: number;
  final_speed: number;
  acquired_skills: string[];
  achievements: Achievement[];
  character_id: string;
  version: string;
  /** "keyboard", "gamepad" or "touch"; empty when the client did not say. */
  input: string;
  /** Width of the play field in pixels; 0 when the client did not say. */
  field_width: number;
  /** Close calls, the best combo and squirrels stomped (since 0.6.0); 0 when the client did not say. */
  near_misses: number;
  best_combo: number;
  stomps: number;
  date: string;
}

function num(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : 0;
}

function str(value: unknown): string {
  return typeof value === "string" ? value : "";
}

function isoDate(value: unknown, fallback: Timestamp | undefined): string {
  const ts = value instanceof Timestamp ? value : fallback;
  return (ts ?? Timestamp.fromMillis(0)).toDate().toISOString();
}

export function toEntry(doc: DocumentSnapshot): Entry {
  const data = doc.data() ?? {};
  const skills: unknown[] = Array.isArray(data.acquired_skills) ? data.acquired_skills : [];
  const achievements: unknown[] = Array.isArray(data.achievements) ? data.achievements : [];
  return {
    id: doc.id,
    name: str(data.name),
    score: num(data.score),
    year: num(data.year),
    month: num(data.month),
    month_reached: num(data.month_reached),
    rocks_destroyed: num(data.rocks_destroyed),
    drops_collected: num(data.drops_collected),
    revives: num(data.revives),
    max_health: num(data.max_health),
    final_speed: num(data.final_speed),
    acquired_skills: skills.map(str),
    achievements: achievements.map((item) => {
      const fields = (typeof item === "object" && item !== null ? item : {}) as Record<string, unknown>;
      return { id: str(fields.id), level: num(fields.level) };
    }),
    character_id: str(data.character_id),
    version: str(data.version),
    input: str(data.input),
    field_width: num(data.field_width),
    near_misses: num(data.near_misses),
    best_combo: num(data.best_combo),
    stomps: num(data.stomps),
    date: isoDate(data.created_at, doc.createTime),
  };
}
