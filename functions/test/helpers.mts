// Shared helpers for the emulator tests. Run them with `npm test`, which starts the Firestore and
// Functions emulators around `npm run test:emulated`.
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { initializeApp } from "firebase-admin/app";
import { Timestamp, getFirestore } from "firebase-admin/firestore";

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  // Never let the Admin SDK below reach a real database.
  throw new Error("FIRESTORE_EMULATOR_HOST is not set: run the tests with `npm test`.");
}

export const PROJECT = process.env.GCLOUD_PROJECT ?? "pistachio-rocksgit-75387-5c432";
export const FIRESTORE_HOST = process.env.FIRESTORE_EMULATOR_HOST;
export const FUNCTIONS_URL = `http://127.0.0.1:5001/${PROJECT}/europe-west3`;

export const db = getFirestore(initializeApp({ projectId: PROJECT }));

export interface Achievement {
  id: string;
  level: number;
}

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
  input: string;
  field_width: number;
  near_misses: number;
  best_combo: number;
  stomps: number;
  date: string;
}

export interface SubmitResult {
  rank: number;
  total: number;
  entry: Entry;
}

export interface ScoresResult {
  version: string;
  total: number;
  entries: Entry[];
}

export interface CallResponse {
  status: number;
  result?: unknown;
  error?: { status: string; message: string };
}

/** Posts a raw callable body (`{"data": ...}` as a string). */
export async function callRaw(name: string, body: string): Promise<CallResponse> {
  const res = await fetch(`${FUNCTIONS_URL}/${name}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body,
  });
  const json = (await res.json()) as Omit<CallResponse, "status">;
  return { status: res.status, ...json };
}

export function call(name: string, data: unknown): Promise<CallResponse> {
  return callRaw(name, JSON.stringify({ data }));
}

/** Calls a function and returns its result, failing the test on an error. */
export async function ok<T>(name: string, data: unknown): Promise<T> {
  const res = await call(name, data);
  assert.equal(res.status, 200, `${name} failed: ${JSON.stringify(res.error)}`);
  assert.equal(res.error, undefined);
  return res.result as T;
}

/** Calls a function and asserts that it fails with the given callable error status. */
export async function fails(name: string, data: unknown, status: string, raw?: string): Promise<string> {
  const res = raw === undefined ? await call(name, data) : await callRaw(name, raw);
  assert.notEqual(res.status, 200, `${name} unexpectedly succeeded: ${JSON.stringify(res.result)}`);
  assert.equal(res.error?.status, status, `${name}: ${JSON.stringify(res.error)}`);
  return res.error?.message ?? "";
}

/** A fresh game version, so every test has a leaderboard of its own. */
export function uniqueVersion(): string {
  return `t-${randomUUID().slice(0, 13)}`;
}

/** The board of the Daily Challenge `daysFromToday` days from today (UTC) for a fresh version. */
export function dailyVersion(daysFromToday = 0): string {
  const day = new Date(Date.now() + daysFromToday * 24 * 3600 * 1000).toISOString().slice(0, 10);
  return `${uniqueVersion()}-daily-${day.replaceAll("-", "")}`;
}

export async function startRun(version: string, characterId = "pistachio"): Promise<string> {
  const { session_id: sessionId } = await ok<{ session_id: string }>("start", {
    version,
    character_id: characterId,
  });
  return sessionId;
}

/** Moves the start of a run into the past, as if it had been started `seconds` ago. */
export async function backdate(sessionId: string, seconds: number): Promise<void> {
  await db.collection("runs").doc(sessionId).update({
    created_at: Timestamp.fromMillis(Date.now() - seconds * 1000),
  });
}

export async function runStatus(sessionId: string): Promise<unknown> {
  const snap = await db.collection("runs").doc(sessionId).get();
  return snap.get("status");
}

/** A plausible result of a run that ended in the first month. */
export function runResult(sessionId: unknown, version: string, overrides: Record<string, unknown> = {}) {
  return {
    session_id: sessionId,
    name: "Tester",
    score: 25,
    year: 0,
    month: 0,
    month_reached: 1,
    rocks_destroyed: 5,
    drops_collected: 2,
    revives: 0,
    max_health: 100,
    final_speed: 300.5,
    acquired_skills: [],
    achievements: [],
    character_id: "pistachio",
    version,
    ...overrides,
  };
}

/** Starts a run and submits it, optionally started `ageSeconds` ago. */
export async function play(
  version: string,
  overrides: Record<string, unknown> = {},
  ageSeconds = 0,
): Promise<SubmitResult> {
  const sessionId = await startRun(version);
  if (ageSeconds > 0) {
    await backdate(sessionId, ageSeconds);
  }
  return ok<SubmitResult>("submit", runResult(sessionId, version, overrides));
}

/** Writes a leaderboard entry directly, bypassing the functions. */
export async function seedEntry(version: string, score: number, createdAtMs: number, name = "Seed"): Promise<string> {
  const ref = db.collection("leaderboard").doc();
  await ref.create({
    name,
    score,
    year: 0,
    month: 0,
    month_reached: 1,
    rocks_destroyed: 0,
    drops_collected: 0,
    revives: 0,
    max_health: 100,
    final_speed: 300,
    acquired_skills: [],
    achievements: [],
    character_id: "pistachio",
    version,
    created_at: Timestamp.fromMillis(createdAtMs),
  });
  return ref.id;
}
