import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { Timestamp } from "firebase-admin/firestore";
import {
  FIRESTORE_HOST,
  FUNCTIONS_URL,
  PROJECT,
  type ScoresResult,
  type SubmitResult,
  backdate,
  call,
  dailyVersion,
  db,
  fails,
  ok,
  play,
  runResult,
  runStatus,
  seedEntry,
  startRun,
  uniqueVersion,
} from "./helpers.mts";

const ISO_DATE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;

describe("start", () => {
  it("creates a pending run and returns its id", async () => {
    const version = uniqueVersion();
    const before = Date.now();
    const sessionId = await startRun(version, "walnut");
    assert.match(sessionId, /^[A-Za-z0-9]{20}$/);

    const run = await db.collection("runs").doc(sessionId).get();
    assert.equal(run.get("status"), "pending");
    assert.equal(run.get("version"), version);
    assert.equal(run.get("character_id"), "walnut");
    const createdAt = run.get("created_at") as Timestamp;
    const expireAt = run.get("expire_at") as Timestamp;
    assert.ok(createdAt instanceof Timestamp);
    assert.ok(expireAt instanceof Timestamp);
    const lifetime = expireAt.toMillis() - before;
    assert.ok(lifetime >= 8 * 3600 * 1000 && lifetime < 8 * 3600 * 1000 + 60 * 1000, `lifetime ${lifetime}`);
  });

  it("rejects malformed input", async () => {
    const cases: unknown[] = [
      null,
      "0.4.0",
      [],
      {},
      { version: "0.4.0" },
      { character_id: "pistachio" },
      { version: 4, character_id: "pistachio" },
      { version: "0.4.0", character_id: null },
      { version: "", character_id: "pistachio" },
      { version: "0.4 0", character_id: "pistachio" },
      { version: "0.4.0", character_id: "a".repeat(33) },
      { version: "0.4.0", character_id: "pistachio/../x" },
    ];
    for (const data of cases) {
      await fails("start", data, "INVALID_ARGUMENT");
    }
  });

  it("opens a Daily Challenge board on its UTC day only", async () => {
    // Today's board, and yesterday's and tomorrow's for clocks that are a little off.
    for (const days of [0, -1, 1]) {
      const version = dailyVersion(days);
      const { entry } = await play(version);
      assert.equal(entry.version, version);
      const scores = await ok<ScoresResult>("scores", { version });
      assert.equal(scores.total, 1);
    }
    for (const version of [dailyVersion(-3), dailyVersion(3), `${uniqueVersion()}-daily-20261340`]) {
      const message = await fails("start", { version, character_id: "walnut" }, "INVALID_ARGUMENT");
      assert.match(message, /Daily Challenge/);
    }
  });
});

describe("submit", () => {
  it("accepts a plausible run and returns rank, total and the entry", async () => {
    const version = uniqueVersion();
    const sessionId = await startRun(version);
    await backdate(sessionId, 400);
    const data = runResult(sessionId, version, {
      name: "Nutty",
      score: 1234,
      year: 1,
      month: 0,
      month_reached: 13,
      rocks_destroyed: 99,
      drops_collected: 7,
      revives: 1,
      max_health: 150,
      final_speed: 412.25,
      acquired_skills: ["shellFortification", "goldenTouch", "shellFortification"],
      achievements: [
        { id: "rainDancer", level: 2, title: "ignored" },
        { id: "rockBreaker", level: 3 },
      ],
      character_id: "chestnut",
      input: "touch",
      field_width: 1250,
      best_combo: 12,
      stomps: 3,
    });
    const result = await ok<SubmitResult>("submit", data);

    assert.equal(result.rank, 1);
    assert.equal(result.total, 1);
    const { id, date, ...entry } = result.entry;
    assert.match(id, /^[A-Za-z0-9]{20}$/);
    assert.match(date, ISO_DATE);
    assert.ok(Math.abs(Date.parse(date) - Date.now()) < 60 * 1000);
    assert.deepEqual(entry, {
      name: "Nutty",
      score: 1234,
      year: 1,
      month: 0,
      month_reached: 13,
      rocks_destroyed: 99,
      drops_collected: 7,
      revives: 1,
      max_health: 150,
      final_speed: 412.25,
      acquired_skills: ["shellFortification", "goldenTouch", "shellFortification"],
      achievements: [
        { id: "rainDancer", level: 2 },
        { id: "rockBreaker", level: 3 },
      ],
      character_id: "chestnut",
      version,
      input: "touch",
      field_width: 1250,
      best_combo: 12,
      stomps: 3,
    });

    const stored = await db.collection("leaderboard").doc(id).get();
    assert.ok(stored.get("created_at") instanceof Timestamp);
    assert.equal(await runStatus(sessionId), "used");

    const scores = await ok<ScoresResult>("scores", { version });
    assert.equal(scores.version, version);
    assert.equal(scores.total, 1);
    assert.deepEqual(scores.entries, [result.entry]);
  });

  it("stores the input method and field width only when they are sent", async () => {
    const version = uniqueVersion();
    for (const missing of [{}, { input: null, field_width: null }]) {
      const { entry } = await play(version, missing);
      assert.equal(entry.input, "");
      assert.equal(entry.field_width, 0);
      const stored = await db.collection("leaderboard").doc(entry.id).get();
      assert.equal(stored.get("input"), undefined);
      assert.equal(stored.get("field_width"), undefined);
    }
    const { entry } = await play(version, { input: "gamepad", field_width: 800 });
    assert.equal(entry.input, "gamepad");
    assert.equal(entry.field_width, 800);
  });

  it("stores the best combo and stomps only when they are sent", async () => {
    const version = uniqueVersion();
    const { entry: older } = await play(version);
    assert.deepEqual([older.best_combo, older.stomps], [0, 0]);
    const stored = await db.collection("leaderboard").doc(older.id).get();
    assert.equal(stored.get("best_combo"), undefined);
    assert.equal(stored.get("stomps"), undefined);
    const { entry } = await play(version, { drops_collected: 4, best_combo: 6, stomps: 1 });
    assert.deepEqual([entry.best_combo, entry.stomps], [6, 1]);
    // An old client's close calls are not kept.
    const { entry: closeCalls } = await play(version, { near_misses: 4 });
    const kept = await db.collection("leaderboard").doc(closeCalls.id).get();
    assert.equal(kept.get("near_misses"), undefined);
  });

  it("ranks against strictly higher scores of the same version", async () => {
    const version = uniqueVersion();
    const ranks: [number, number][] = [];
    for (const score of [100, 300, 200, 200, 400]) {
      const { rank, total } = await play(version, { score });
      ranks.push([rank, total]);
    }
    assert.deepEqual(ranks, [
      [1, 1],
      [1, 2],
      [2, 3],
      [2, 4],
      [1, 5],
    ]);
  });

  it("accepts a run only once", async () => {
    const version = uniqueVersion();
    const sessionId = await startRun(version);
    await ok("submit", runResult(sessionId, version));
    await fails("submit", runResult(sessionId, version), "FAILED_PRECONDITION");
    const scores = await ok<ScoresResult>("scores", { version });
    assert.equal(scores.total, 1);
  });

  it("uses up a run that was rejected", async () => {
    const version = uniqueVersion();
    const sessionId = await startRun(version);
    await fails("submit", runResult(sessionId, version, { score: 100000 }), "PERMISSION_DENIED");
    assert.equal(await runStatus(sessionId), "used");
    await fails("submit", runResult(sessionId, version), "FAILED_PRECONDITION");
  });

  it("does not use up a run on malformed input", async () => {
    const version = uniqueVersion();
    const sessionId = await startRun(version);
    await fails("submit", runResult(sessionId, version, { score: "25" }), "INVALID_ARGUMENT");
    assert.equal(await runStatus(sessionId), "pending");
    await ok("submit", runResult(sessionId, version));
  });

  it("rejects unknown and expired runs", async () => {
    const version = uniqueVersion();
    await fails("submit", runResult("AAAAAAAAAAAAAAAAAAAA", version), "NOT_FOUND");
    await fails("submit", runResult("runs/../leaderboard", version), "NOT_FOUND");
    await fails("submit", runResult("x".repeat(100), version), "NOT_FOUND");
    await fails("submit", runResult("", version), "INVALID_ARGUMENT");
    await fails("submit", runResult(42, version), "INVALID_ARGUMENT");

    const sessionId = await startRun(version);
    await db.collection("runs").doc(sessionId).update({ expire_at: Timestamp.fromMillis(Date.now() - 1000) });
    await fails("submit", runResult(sessionId, version), "NOT_FOUND");
  });

  it("rejects a version that differs from the run's", async () => {
    const version = uniqueVersion();
    const sessionId = await startRun(version);
    await fails("submit", runResult(sessionId, version, { version: "0.0.1" }), "INVALID_ARGUMENT");
    assert.equal(await runStatus(sessionId), "used");
  });

  it("rejects a high score without the time and rocks to earn it", async () => {
    const version = uniqueVersion();
    const sessionId = await startRun(version);
    const message = await fails(
      "submit",
      runResult(sessionId, version, { score: 100000, rocks_destroyed: 0 }),
      "PERMISSION_DENIED",
    );
    assert.match(message, /score/);
    const scores = await ok<ScoresResult>("scores", { version });
    assert.equal(scores.total, 0);
  });

  it("rejects more months than the time since start allows", async () => {
    const version = uniqueVersion();
    // One year = 12 months × 30 s = 360 s; up to 60 s of clock slack are allowed.
    const year = { year: 1, month: 0, month_reached: 13 };
    const fresh = await startRun(version);
    await fails("submit", runResult(fresh, version, year), "PERMISSION_DENIED");

    const early = await startRun(version);
    await backdate(early, 290);
    await fails("submit", runResult(early, version, year), "PERMISSION_DENIED");

    const onTime = await startRun(version);
    await backdate(onTime, 310);
    await ok("submit", runResult(onTime, version, year));
  });

  it("checks every range", async () => {
    const version = uniqueVersion();
    const longAgo = 40 * 24 * 3600;
    const cases: [string, Record<string, unknown>][] = [
      ["negative score", { score: -1 }],
      ["negative year", { year: -1, month_reached: 0 }],
      ["negative month", { month: -1, month_reached: 0 }],
      ["month 12", { month: 12, month_reached: 13 }],
      ["month_reached too high", { month_reached: 2 }],
      ["month_reached too low", { year: 1, month_reached: 11 }],
      ["more than 1000 months", { year: 84, month: 0, month_reached: 1009 }],
      ["too many rocks", { rocks_destroyed: 351, score: 0 }],
      ["score above the bound", { rocks_destroyed: 0, score: 5031 }],
      ["negative rocks", { rocks_destroyed: -1 }],
      ["negative drops", { drops_collected: -1 }],
      ["too many drops", { drops_collected: 100001 }],
      ["negative revives", { revives: -1 }],
      ["too many revives", { revives: 51 }],
      ["max_health too high", { max_health: 100000.5 }],
      ["negative final_speed", { final_speed: -0.5 }],
      ["too many skills", { acquired_skills: Array<string>(1101).fill("extraLife") }],
      ["skill id too long", { acquired_skills: ["a".repeat(41)] }],
      ["empty skill id", { acquired_skills: [""] }],
      ["skill id with spaces", { acquired_skills: ["extra life"] }],
      ["too many achievements", { achievements: Array(21).fill({ id: "rainDancer", level: 2 }) }],
      ["achievement level 0", { achievements: [{ id: "rainDancer", level: 0 }] }],
      ["achievement level 1001", { achievements: [{ id: "rainDancer", level: 1001 }] }],
      ["achievement id with markup", { achievements: [{ id: "<b>hi</b>", level: 2 }] }],
      ["character_id with spaces", { character_id: "pista chio" }],
      ["character_id too long", { character_id: "p".repeat(33) }],
      ["unknown input", { input: "mouse" }],
      ["empty input", { input: "" }],
      ["field_width too small", { field_width: 399 }],
      ["field_width too large", { field_width: 4001 }],
      ["negative best_combo", { best_combo: -1 }],
      ["negative stomps", { stomps: -1 }],
      ["too many stomps", { stomps: 13 }],
      ["best combo without drops, stomps or rocks behind it", { rocks_destroyed: 5, drops_collected: 3, stomps: 1, best_combo: 10 }],
      ["score above the bound with stomps", { rocks_destroyed: 0, stomps: 2, score: 5030 + 2 * 250 + 1 }],
      ["score above the bound with rocks", { rocks_destroyed: 1, score: 5030 + 600 + 1 }],
    ];
    for (const [label, overrides] of cases) {
      const sessionId = await startRun(version);
      await backdate(sessionId, longAgo);
      const res = await call("submit", runResult(sessionId, version, overrides));
      assert.equal(res.error?.status, "PERMISSION_DENIED", `${label}: ${JSON.stringify(res)}`);
    }

    // 1e400 is valid JSON and parses to Infinity.
    const sessionId = await startRun(version);
    const body = JSON.stringify({ data: runResult(sessionId, version, { max_health: 7 }) }).replace(
      '"max_health":7',
      '"max_health":1e400',
    );
    await fails("submit", null, "PERMISSION_DENIED", body);

    // The bounds themselves are accepted.
    const edge: Record<string, unknown>[] = [
      { rocks_destroyed: 0, score: 5030 },
      { rocks_destroyed: 350, score: 30 + 350 * 600 + 5000 },
      { rocks_destroyed: 2, drops_collected: 90, stomps: 12, best_combo: 104, score: 30 + 2 * 600 + 12 * 250 + 5000 },
      { year: 83, month: 4, month_reached: 1000, revives: 50, drops_collected: 100000 },
      { max_health: 100000, final_speed: 0, acquired_skills: Array<string>(1100).fill("a".repeat(40)) },
      { achievements: Array(20).fill({ id: "shellEvader", level: 1000 }) },
      { character_id: "Nut_1.2-3", month_reached: 0 },
      { input: "keyboard", field_width: 400 },
      { input: "touch", field_width: 4000 },
    ];
    for (const overrides of edge) {
      await play(version, overrides, longAgo);
    }
    const scores = await ok<ScoresResult>("scores", { version });
    assert.equal(scores.total, edge.length);
  });

  it("rejects malformed fields without using up the run", async () => {
    const version = uniqueVersion();
    const sessionId = await startRun(version);
    const valid = runResult(sessionId, version);
    const without = (field: string) => Object.fromEntries(Object.entries(valid).filter(([key]) => key !== field));
    const cases: [string, unknown][] = [
      ["null data", null],
      ["array data", [valid]],
      ["missing name", without("name")],
      ["missing score", without("score")],
      ["missing achievements", without("achievements")],
      ["missing version", without("version")],
      ["name is a number", { ...valid, name: 5 }],
      ["name is null", { ...valid, name: null }],
      ["name of 1001 characters", { ...valid, name: "n".repeat(1001) }],
      ["score is a string", { ...valid, score: "25" }],
      ["score is a fraction", { ...valid, score: 25.5 }],
      ["score is too big for an integer", { ...valid, score: 2 ** 60 }],
      ["year is null", { ...valid, year: null }],
      ["month is a boolean", { ...valid, month: true }],
      ["month_reached is a fraction", { ...valid, month_reached: 1.5 }],
      ["rocks_destroyed is an array", { ...valid, rocks_destroyed: [5] }],
      ["drops_collected is a string", { ...valid, drops_collected: "2" }],
      ["revives is an object", { ...valid, revives: {} }],
      ["max_health is a string", { ...valid, max_health: "100" }],
      ["final_speed is null", { ...valid, final_speed: null }],
      ["acquired_skills is a string", { ...valid, acquired_skills: "extraLife" }],
      ["acquired_skills holds a number", { ...valid, acquired_skills: [1] }],
      ["achievements is an object", { ...valid, achievements: { id: "rainDancer", level: 2 } }],
      ["achievement is a string", { ...valid, achievements: ["rainDancer"] }],
      ["achievement id is a number", { ...valid, achievements: [{ id: 1, level: 2 }] }],
      ["achievement level is a fraction", { ...valid, achievements: [{ id: "rainDancer", level: 1.5 }] }],
      ["achievement without level", { ...valid, achievements: [{ id: "rainDancer" }] }],
      ["character_id is a number", { ...valid, character_id: 1 }],
      ["version is a number", { ...valid, version: 1 }],
      ["input is a number", { ...valid, input: 1 }],
      ["input is an array", { ...valid, input: ["touch"] }],
      ["field_width is a fraction", { ...valid, field_width: 1250.5 }],
      ["field_width is a string", { ...valid, field_width: "1250" }],
    ];
    for (const [label, data] of cases) {
      const res = await call("submit", data);
      assert.equal(res.error?.status, "INVALID_ARGUMENT", `${label}: ${JSON.stringify(res)}`);
    }
    assert.equal(await runStatus(sessionId), "pending");
    await ok("submit", valid);
  });

  it("cleans the name", async () => {
    const version = uniqueVersion();
    const cases: [string, string][] = [
      ["Pistachio Pete", "Pistachio Pete"],
      ["  Mr\u0000  \t Nut​‮  ", "Mr Nut"],
      ["a\nb\r\nc", "a b c"],
      ["Zero​width⁠joined", "Zerowidthjoined"],
      ["‮evilRTL", "evilRTL"],
      [" Non　breaking spaces﻿", "Non breaking spaces"],
      ["", "Anonymous Nut"],
      ["   \n\t ", "Anonymous Nut"],
      ["​‍\u0007", "Anonymous Nut"],
      ["éclair", "éclair"],
      ["Ünïcödé Nüt ✨", "Ünïcödé Nüt ✨"],
      ["abcdefghijklmnopqrstuvwxyz", "abcdefghijklmnopqrst"],
      ["abcdefghijklmnopqrs tuv", "abcdefghijklmnopqrs"],
      ["🌰".repeat(25), "🌰".repeat(20)],
      ["\uD800lone surrogate", "lone surrogate"],
    ];
    for (const [raw, expected] of cases) {
      const { entry } = await play(version, { name: raw });
      assert.equal(entry.name, expected, `name ${JSON.stringify(raw)}`);
    }
  });
});

describe("scores", () => {
  it("orders by score, then by date, and caps the limit", async () => {
    const version = uniqueVersion();
    const base = Date.UTC(2026, 0, 1);
    const ids: string[] = [];
    for (let i = 0; i < 55; i++) {
      // Scores 0..54 in shuffled order; three entries share the top score.
      ids.push(await seedEntry(version, (i * 7) % 55, base + i * 1000, `Seed ${i}`));
    }
    const tieEarly = await seedEntry(version, 54, base - 5000, "Early");
    const tieLate = await seedEntry(version, 54, base + 100000, "Late");

    const all = await ok<ScoresResult>("scores", { version, limit: 500 });
    assert.equal(all.total, 57);
    assert.equal(all.entries.length, 50);
    const scores = all.entries.map((entry) => entry.score);
    assert.deepEqual(scores, [...scores].sort((a, b) => b - a));
    const top = all.entries.filter((entry) => entry.score === 54).map((entry) => entry.id);
    assert.equal(top[0], tieEarly);
    assert.equal(top[top.length - 1], tieLate);
    for (const entry of all.entries) {
      assert.match(entry.date, ISO_DATE);
      assert.equal(entry.version, version);
    }
    assert.equal(all.entries[0].date, new Date(base - 5000).toISOString());

    const byDefault = await ok<ScoresResult>("scores", { version });
    assert.equal(byDefault.entries.length, 20);
    assert.deepEqual(byDefault.entries, all.entries.slice(0, 20));
    const withNull = await ok<ScoresResult>("scores", { version, limit: null });
    assert.equal(withNull.entries.length, 20);
    const three = await ok<ScoresResult>("scores", { version, limit: 3 });
    assert.deepEqual(three.entries, all.entries.slice(0, 3));
    const fifty = await ok<ScoresResult>("scores", { version, limit: 50 });
    assert.equal(fifty.entries.length, 50);
  });

  it("keeps versions apart", async () => {
    const a = uniqueVersion();
    const b = uniqueVersion();
    await play(a, { score: 500 });
    await play(a, { score: 400 });
    const inB = await play(b, { score: 100 });
    assert.equal(inB.rank, 1);
    assert.equal(inB.total, 1);

    const scoresA = await ok<ScoresResult>("scores", { version: a });
    const scoresB = await ok<ScoresResult>("scores", { version: b });
    assert.equal(scoresA.total, 2);
    assert.deepEqual(
      scoresA.entries.map((entry) => entry.score),
      [500, 400],
    );
    assert.equal(scoresB.total, 1);
    assert.deepEqual(scoresB.entries, [inB.entry]);

    const empty = await ok<ScoresResult>("scores", { version: uniqueVersion() });
    assert.equal(empty.total, 0);
    assert.deepEqual(empty.entries, []);
  });

  it("rejects malformed input", async () => {
    const version = uniqueVersion();
    const cases: unknown[] = [
      null,
      {},
      { version: 4 },
      { version: "" },
      { version: "0.4.0 beta" },
      { version, limit: 0 },
      { version, limit: -5 },
      { version, limit: 2.5 },
      { version, limit: "10" },
    ];
    for (const data of cases) {
      await fails("scores", data, "INVALID_ARGUMENT");
    }
  });
});

describe("access", () => {
  it("answers CORS preflights from the web build", async () => {
    for (const name of ["start", "submit", "scores"]) {
      const res = await fetch(`${FUNCTIONS_URL}/${name}`, {
        method: "OPTIONS",
        headers: {
          "Origin": "https://pistachio.rocks",
          "Access-Control-Request-Method": "POST",
          "Access-Control-Request-Headers": "content-type",
        },
      });
      assert.equal(res.status, 204, name);
      assert.equal(res.headers.get("access-control-allow-origin"), "https://pistachio.rocks", name);
      assert.match(res.headers.get("access-control-allow-methods") ?? "", /POST/, name);
      assert.match(res.headers.get("access-control-allow-headers") ?? "", /content-type/i, name);
    }

    const res = await fetch(`${FUNCTIONS_URL}/scores`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "Origin": "https://pistachio.rocks" },
      body: JSON.stringify({ data: { version: uniqueVersion() } }),
    });
    assert.equal(res.status, 200);
    assert.equal(res.headers.get("access-control-allow-origin"), "https://pistachio.rocks");
  });

  it("works without an Origin header (native clients)", async () => {
    const res = await fetch(`${FUNCTIONS_URL}/scores`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ data: { version: uniqueVersion() } }),
    });
    assert.equal(res.status, 200);
    assert.deepEqual(Object.keys((await res.json()) as object), ["result"]);
  });

  it("denies clients direct access to Firestore", async () => {
    const version = uniqueVersion();
    const { entry } = await play(version);
    const documents = `http://${FIRESTORE_HOST}/v1/projects/${PROJECT}/databases/(default)/documents`;

    const read = await fetch(`${documents}/leaderboard/${entry.id}`);
    assert.equal(read.status, 403);
    const list = await fetch(`${documents}/runs`);
    assert.equal(list.status, 403);
    const write = await fetch(`${documents}/leaderboard?documentId=forged`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ fields: { score: { integerValue: "999999" }, version: { stringValue: version } } }),
    });
    assert.equal(write.status, 403);
  });
});
