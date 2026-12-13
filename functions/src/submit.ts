import { type DocumentReference, FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/https";
import * as logger from "firebase-functions/logger";
import {
  CALLABLE_OPTIONS,
  CLOCK_SLACK_SECONDS,
  ID_PATTERN,
  INPUT_KINDS,
  LEADERBOARD,
  MAX_ACHIEVEMENTS,
  MAX_ACHIEVEMENT_LEVEL,
  MAX_DROPS,
  MAX_FIELD_WIDTH,
  MAX_MONTHS,
  MAX_NEAR_MISSES_PER_SECOND,
  MAX_POINTS_PER_NEAR_MISS,
  MAX_POINTS_PER_ROCK,
  MAX_POINTS_PER_STOMP,
  MAX_REVIVES,
  MAX_ROCKS_PER_SECOND,
  MAX_SKILLS,
  MAX_STAT,
  MAX_STOMPS_PER_SECOND,
  MIN_FIELD_WIDTH,
  NAME_MAX_RAW_LENGTH,
  ROCK_SLACK,
  RUNS,
  SCORE_SLACK,
  SECONDS_PER_MONTH,
  SESSION_ID_PATTERN,
  SHORT_ID_PATTERN,
  STOMP_SLACK,
} from "./config";
import { type Achievement, toEntry } from "./entry";
import { cleanName } from "./name";
import {
  type Fields,
  denied,
  invalid,
  optionalInt,
  optionalString,
  requireArray,
  requireInt,
  requireNumber,
  requireObject,
  requireString,
} from "./validation";

interface Submission {
  sessionId: string;
  name: string;
  score: number;
  year: number;
  month: number;
  monthReached: number;
  rocksDestroyed: number;
  dropsCollected: number;
  revives: number;
  maxHealth: number;
  finalSpeed: number;
  acquiredSkills: string[];
  achievements: Achievement[];
  characterId: string;
  version: string;
  input: string | null;
  fieldWidth: number | null;
  nearMisses: number | null;
  bestCombo: number | null;
  stomps: number | null;
}

function notFound(): HttpsError {
  return new HttpsError("not-found", "This run is unknown or has expired.");
}

/** Type checks only (INVALID_ARGUMENT). Ranges are checked by `implausibility`. */
function parseSubmission(data: Fields): Submission {
  const sessionId = requireString(data, "session_id");
  if (sessionId.length === 0 || sessionId.length > 128) {
    throw invalid("\"session_id\" must be a non-empty string.");
  }
  const name = requireString(data, "name");
  if (name.length > NAME_MAX_RAW_LENGTH) {
    throw invalid("\"name\" is too long.");
  }
  const acquiredSkills = requireArray(data, "acquired_skills").map((item, i) => {
    if (typeof item !== "string") {
      throw invalid(`"acquired_skills[${i}]" must be a string.`);
    }
    return item;
  });
  const achievements = requireArray(data, "achievements").map((item, i): Achievement => {
    if (typeof item !== "object" || item === null || Array.isArray(item)) {
      throw invalid(`"achievements[${i}]" must be an object.`);
    }
    const fields = item as Fields;
    if (typeof fields.id !== "string") {
      throw invalid(`"achievements[${i}].id" must be a string.`);
    }
    if (typeof fields.level !== "number" || !Number.isSafeInteger(fields.level)) {
      throw invalid(`"achievements[${i}].level" must be an integer.`);
    }
    return { id: fields.id, level: fields.level };
  });
  return {
    sessionId,
    name,
    score: requireInt(data, "score"),
    year: requireInt(data, "year"),
    month: requireInt(data, "month"),
    monthReached: requireInt(data, "month_reached"),
    rocksDestroyed: requireInt(data, "rocks_destroyed"),
    dropsCollected: requireInt(data, "drops_collected"),
    revives: requireInt(data, "revives"),
    maxHealth: requireNumber(data, "max_health"),
    finalSpeed: requireNumber(data, "final_speed"),
    acquiredSkills,
    achievements,
    characterId: requireString(data, "character_id"),
    version: requireString(data, "version"),
    input: optionalString(data, "input"),
    fieldWidth: optionalInt(data, "field_width"),
    nearMisses: optionalInt(data, "near_misses"),
    bestCombo: optionalInt(data, "best_combo"),
    stomps: optionalInt(data, "stomps"),
  };
}

/**
 * Returns why a submission cannot be a real run, or null if it is plausible.
 *
 * The game gives 1 point per second survived (a month lasts 30 s) and round(size / 10) points per
 * smashed rock (size ≤ 40; ×10 with Golden Touch or Gold Rain; a Seismic Slam or Ground Pound
 * gives 10 per rock). Since 0.6.0 a close call gives 3 points and landing on a squirrel 25, and a
 * combo multiplies all of these by up to 5. The game runs in real time and pauses only add time,
 * so the months played cannot exceed the time since `start`.
 */
function implausibility(s: Submission, elapsedSeconds: number): string | null {
  if (!ID_PATTERN.test(s.characterId)) {
    return "character_id is not a valid id";
  }
  const nearMisses = s.nearMisses ?? 0;
  const stomps = s.stomps ?? 0;
  const counts: [string, number][] = [
    ["score", s.score],
    ["year", s.year],
    ["month", s.month],
    ["month_reached", s.monthReached],
    ["rocks_destroyed", s.rocksDestroyed],
    ["drops_collected", s.dropsCollected],
    ["revives", s.revives],
    ["near_misses", nearMisses],
    ["best_combo", s.bestCombo ?? 0],
    ["stomps", stomps],
  ];
  for (const [field, value] of counts) {
    if (value < 0) {
      return `${field} is negative`;
    }
  }
  if (s.month > 11) {
    return "month must be 0 to 11";
  }
  const months = s.year * 12 + s.month;
  if (months > MAX_MONTHS) {
    return "the run is too long";
  }
  if (s.monthReached < months || s.monthReached > months + 1) {
    return "month_reached does not match year and month";
  }
  if (months * SECONDS_PER_MONTH > elapsedSeconds + CLOCK_SLACK_SECONDS) {
    return "the run is longer than the time since it was started";
  }
  const secondsPlayed = months * SECONDS_PER_MONTH + SECONDS_PER_MONTH;
  if (s.rocksDestroyed > MAX_ROCKS_PER_SECOND * secondsPlayed + ROCK_SLACK) {
    return "too many rocks destroyed for the time survived";
  }
  if (nearMisses > MAX_NEAR_MISSES_PER_SECOND * secondsPlayed) {
    return "too many close calls for the time survived";
  }
  if (stomps > MAX_STOMPS_PER_SECOND * secondsPlayed + STOMP_SLACK) {
    return "too many squirrels stomped for the time survived";
  }
  // Every combo step is a close call, a stomp or a slam or hit that smashed rocks.
  if ((s.bestCombo ?? 0) > nearMisses + stomps + s.rocksDestroyed) {
    return "best_combo is higher than the close calls, stomps and rocks behind it";
  }
  const earnable =
    secondsPlayed +
    s.rocksDestroyed * MAX_POINTS_PER_ROCK +
    nearMisses * MAX_POINTS_PER_NEAR_MISS +
    stomps * MAX_POINTS_PER_STOMP +
    SCORE_SLACK;
  if (s.score > earnable) {
    return "the score is too high for the time survived and the rocks destroyed";
  }
  if (s.dropsCollected > MAX_DROPS) {
    return "too many drops collected";
  }
  if (s.revives > MAX_REVIVES) {
    return "too many revives";
  }
  const stats: [string, number][] = [
    ["max_health", s.maxHealth],
    ["final_speed", s.finalSpeed],
  ];
  for (const [field, value] of stats) {
    if (!Number.isFinite(value) || value < 0 || value > MAX_STAT) {
      return `${field} is out of range`;
    }
  }
  if (s.acquiredSkills.length > MAX_SKILLS) {
    return "too many skills";
  }
  if (!s.acquiredSkills.every((id) => SHORT_ID_PATTERN.test(id))) {
    return "acquired_skills contains an invalid id";
  }
  if (s.achievements.length > MAX_ACHIEVEMENTS) {
    return "too many achievements";
  }
  for (const achievement of s.achievements) {
    if (!SHORT_ID_PATTERN.test(achievement.id)) {
      return "achievements contains an invalid id";
    }
    if (achievement.level < 1 || achievement.level > MAX_ACHIEVEMENT_LEVEL) {
      return "an achievement level is out of range";
    }
  }
  if (s.input !== null && !INPUT_KINDS.includes(s.input)) {
    return "input is not keyboard, gamepad or touch";
  }
  if (s.fieldWidth !== null && (s.fieldWidth < MIN_FIELD_WIDTH || s.fieldWidth > MAX_FIELD_WIDTH)) {
    return "field_width is out of range";
  }
  return null;
}

type Outcome = { error: HttpsError } | { entryRef: DocumentReference };

/**
 * `submit({session_id, name, score, ...})` → `{rank, total, entry}`
 *
 * Every run can be submitted once: the run is marked as used in the same transaction that checks
 * it, whether the score is accepted or rejected. Malformed requests (INVALID_ARGUMENT before the
 * run is read) do not use up the run.
 */
export const submit = onCall(CALLABLE_OPTIONS, async (request) => {
  const s = parseSubmission(requireObject(request.data));
  if (!SESSION_ID_PATTERN.test(s.sessionId)) {
    throw notFound();
  }
  const name = cleanName(s.name);

  const db = getFirestore();
  const runRef = db.collection(RUNS).doc(s.sessionId);
  const leaderboard = db.collection(LEADERBOARD);

  const outcome = await db.runTransaction(async (tx): Promise<Outcome> => {
    const run = await tx.get(runRef);
    const createdAt = run.get("created_at") as unknown;
    const expireAt = run.get("expire_at") as unknown;
    const nowMs = Date.now();
    if (
      !run.exists ||
      !(createdAt instanceof Timestamp) ||
      (expireAt instanceof Timestamp && expireAt.toMillis() <= nowMs)
    ) {
      return { error: notFound() };
    }
    if (run.get("status") !== "pending") {
      return { error: new HttpsError("failed-precondition", "This run has already been submitted.") };
    }

    let rejection: HttpsError | null = null;
    if (run.get("version") !== s.version) {
      rejection = invalid("\"version\" does not match the version the run was started with.");
    } else {
      const reason = implausibility(s, (nowMs - createdAt.toMillis()) / 1000);
      if (reason !== null) {
        rejection = denied(`The run was rejected: ${reason}.`);
      }
    }
    if (rejection !== null) {
      tx.update(runRef, {
        status: "used",
        used_at: FieldValue.serverTimestamp(),
        accepted: false,
        reason: rejection.message,
      });
      return { error: rejection };
    }

    const entryRef = leaderboard.doc();
    tx.create(entryRef, {
      name,
      score: s.score,
      year: s.year,
      month: s.month,
      month_reached: s.monthReached,
      rocks_destroyed: s.rocksDestroyed,
      drops_collected: s.dropsCollected,
      revives: s.revives,
      max_health: s.maxHealth,
      final_speed: s.finalSpeed,
      acquired_skills: s.acquiredSkills,
      achievements: s.achievements.map(({ id, level }) => ({ id, level })),
      character_id: s.characterId,
      version: s.version,
      // Optional: stored only when the client sent them.
      ...(s.input !== null ? { input: s.input } : {}),
      ...(s.fieldWidth !== null ? { field_width: s.fieldWidth } : {}),
      ...(s.nearMisses !== null ? { near_misses: s.nearMisses } : {}),
      ...(s.bestCombo !== null ? { best_combo: s.bestCombo } : {}),
      ...(s.stomps !== null ? { stomps: s.stomps } : {}),
      created_at: FieldValue.serverTimestamp(),
    });
    tx.update(runRef, {
      status: "used",
      used_at: FieldValue.serverTimestamp(),
      accepted: true,
      entry_id: entryRef.id,
    });
    return { entryRef };
  });

  if ("error" in outcome) {
    logger.warn("Run not accepted", {
      session_id: s.sessionId,
      code: outcome.error.code,
      reason: outcome.error.message,
    });
    throw outcome.error;
  }

  const sameVersion = leaderboard.where("version", "==", s.version);
  const [entrySnap, higher, total] = await Promise.all([
    outcome.entryRef.get(),
    sameVersion.where("score", ">", s.score).count().get(),
    sameVersion.count().get(),
  ]);
  const result = {
    rank: higher.data().count + 1,
    total: total.data().count,
    entry: toEntry(entrySnap),
  };
  logger.info("Score accepted", {
    session_id: s.sessionId,
    entry_id: outcome.entryRef.id,
    version: s.version,
    score: s.score,
    rank: result.rank,
    total: result.total,
  });
  return result;
});
