import type { CallableOptions } from "firebase-functions/https";

/** Options shared by every callable function. */
export const CALLABLE_OPTIONS: CallableOptions = {
  region: "europe-west3",
  // The web build calls from https://pistachio.rocks; native clients send no Origin.
  cors: true,
  maxInstances: 10,
  enforceAppCheck: false,
};

/** One document per started run (session). Deleted by a TTL policy on `expire_at`. */
export const RUNS = "runs";
/** One document per accepted score. */
export const LEADERBOARD = "leaderboard";

/** How long a run can be submitted after `start`. */
export const RUN_LIFETIME_MS = 8 * 60 * 60 * 1000;

/** `version` and `character_id`. */
export const ID_PATTERN = /^[A-Za-z0-9._-]{1,32}$/;
/** The board of a Daily Challenge: `<game version>-daily-<yyyymmdd>` (UTC). */
export const DAILY_PATTERN = /-daily-(\d{4})(\d{2})(\d{2})$/;
/** A day's board opens this long before and closes this long after its UTC day (clock slack). */
export const DAILY_SLACK_MS = 24 * 60 * 60 * 1000;
/** Skill and achievement ids. */
export const SHORT_ID_PATTERN = /^[A-Za-z0-9._-]{1,40}$/;
/** Firestore auto ids (20 characters) and anything else that is a valid plain document id. */
export const SESSION_ID_PATTERN = /^[A-Za-z0-9]{1,64}$/;

export const DEFAULT_NAME = "Anonymous Nut";
export const NAME_MAX_CODE_POINTS = 20;
/** Raw names longer than this (UTF-16 code units) are rejected before cleaning. */
export const NAME_MAX_RAW_LENGTH = 1000;

export const DEFAULT_LIMIT = 20;
export const MAX_LIMIT = 50;

/** Game rules behind the plausibility checks (see submit.ts). */
export const SECONDS_PER_MONTH = 30;
export const CLOCK_SLACK_SECONDS = 60;
export const MAX_MONTHS = 1000;
export const MAX_ROCKS_PER_SECOND = 10;
/** A combo multiplies the points of rocks, slams, stomps and close calls by up to 5 (since 0.6.0). */
export const MAX_COMBO_MULTIPLIER = 5;
/** 4 points for the biggest rock, ×10 with Golden Touch or Gold Rain, ×5 combo. */
export const MAX_POINTS_PER_ROCK = 200;
/** A close call (a rock landing right beside the nut) is worth 3 points, ×5 combo. */
export const MAX_POINTS_PER_NEAR_MISS = 15;
/** Close calls need rocks landing within ~110 px of the nut: far fewer than 3 a second. */
export const MAX_NEAR_MISSES_PER_SECOND = 3;
/** Landing on a squirrel is worth 25 points, ×5 combo. */
export const MAX_POINTS_PER_STOMP = 125;
/** One squirrel at a time, at least ~9 s apart. */
export const MAX_STOMPS_PER_SECOND = 0.25;
export const STOMP_SLACK = 5;
export const SCORE_SLACK = 5000;
export const ROCK_SLACK = 50;
export const MAX_SKILLS = 1100;
export const MAX_ACHIEVEMENTS = 20;
export const MAX_ACHIEVEMENT_LEVEL = 1000;
export const MAX_STAT = 100000;
export const MAX_REVIVES = 50;
export const MAX_DROPS = 100000;

/** How the nut was steered most of the run (optional, shown on the leaderboard). */
export const INPUT_KINDS: readonly string[] = ["keyboard", "gamepad", "touch"];
/** Bounds of the optional `field_width`: the play field's width in pixels (800 is the classic window). */
export const MIN_FIELD_WIDTH = 400;
export const MAX_FIELD_WIDTH = 4000;
