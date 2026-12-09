import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/https";
import { CALLABLE_OPTIONS, RUNS, RUN_LIFETIME_MS } from "./config";
import { requireId, requireObject } from "./validation";

/**
 * `start({version, character_id})` → `{session_id}`
 *
 * Opens a run. Its server-side start time bounds how long the run can have lasted when it is
 * submitted, and it can be submitted once within 8 hours.
 */
export const start = onCall(CALLABLE_OPTIONS, async (request) => {
  const data = requireObject(request.data);
  const version = requireId(data, "version");
  const characterId = requireId(data, "character_id");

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
