/**
 * Cloud Functions for the online leaderboard of Pistachio.
 *
 * Callable functions (region europe-west3), see docs/RELEASING.md for the API:
 * - start:  opens a run and returns its session id,
 * - submit: checks a finished run and stores it on the leaderboard,
 * - scores: returns the best entries of one game version.
 */
import { initializeApp } from "firebase-admin/app";

initializeApp();

export { start } from "./start";
export { submit } from "./submit";
export { scores } from "./scores";
