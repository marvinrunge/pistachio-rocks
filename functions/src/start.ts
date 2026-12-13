import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/https";
import { CALLABLE_OPTIONS, DAILY_PATTERN, DAILY_SLACK_MS, RUNS, RUN_LIFETIME_MS } from "./config";
import { invalid, requireId, requireObject } from "./validation";

/**
 * Whether a run of `version` may start at `nowMs`: always, except that the board of a Daily
 * Challenge only takes runs started on its UTC day (give or take a day of clock slack).
 */
export function isOpen(version: string, nowMs: number): boolean {
  const match = DAILY_PATTERN.exec(version);
  if (match === null) {
    return true;
  }
  const [year, month, day] = [Number(match[1]), Number(match[2]), Number(match[3])];
  const start = Date.UTC(year, month - 1, day);
  const date = new Date(start);
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) {
    return false;
  }
  return nowMs >= start - DAILY_SLACK_MS && nowMs < start + 24 * 60 * 60 * 1000 + DAILY_SLACK_MS;
}

/**
 * `start({version, character_id})` → `{session_id}`
 *
 * Opens a run. Its server-side start time bounds how long the run can have lasted when it is
 * submitted, and it can be submitted once within 8 hours. A Daily Challenge passes the version of
 * its day's board, `<version>-daily-<yyyymmdd>`, which is open on that UTC day only.
 */
export const start = onCall(CALLABLE_OPTIONS, async (request) => {
  const data = requireObject(request.data);
  const version = requireId(data, "version");
  const characterId = requireId(data, "character_id");
  if (!isOpen(version, Date.now())) {
    throw invalid("This Daily Challenge is not open.");
  }

  const ref = getFirestore().collection(RUNS).doc();
  await ref.create({
    created_at: FieldValue.serverTimestamp(),
    expire_at: Timestamp.fromMillis(Date.now() + RUN_LIFETIME_MS),
    status: "pending",
    version,
    character_id: characterId,
  });
  return { session_id: ref.id };
});
