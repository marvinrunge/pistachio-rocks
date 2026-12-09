import { getFirestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/https";
import { CALLABLE_OPTIONS, DEFAULT_LIMIT, LEADERBOARD, MAX_LIMIT } from "./config";
import { toEntry } from "./entry";
import { invalid, requireId, requireObject } from "./validation";

/**
 * `scores({version, limit?})` → `{version, total, entries}`
 *
 * The best entries of one game version: score descending, earlier entries first on equal scores.
 * `limit` defaults to 20 and is capped at 50.
 */
export const scores = onCall(CALLABLE_OPTIONS, async (request) => {
  const data = requireObject(request.data);
  const version = requireId(data, "version");
  let limit = DEFAULT_LIMIT;
  if (data.limit !== undefined && data.limit !== null) {
    if (typeof data.limit !== "number" || !Number.isSafeInteger(data.limit) || data.limit < 1) {
      throw invalid("\"limit\" must be a positive integer.");
    }
    limit = Math.min(data.limit, MAX_LIMIT);
  }

  const sameVersion = getFirestore().collection(LEADERBOARD).where("version", "==", version);
  const [snapshot, total] = await Promise.all([
    sameVersion.orderBy("score", "desc").orderBy("created_at", "asc").limit(limit).get(),
    sameVersion.count().get(),
  ]);
  return {
    version,
    total: total.data().count,
    entries: snapshot.docs.map(toEntry),
  };
});
