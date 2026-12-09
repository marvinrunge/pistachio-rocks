import { HttpsError } from "firebase-functions/https";
import { ID_PATTERN } from "./config";

export type Fields = Record<string, unknown>;

/** INVALID_ARGUMENT: the request is malformed (missing field, wrong JSON type). */
export function invalid(message: string): HttpsError {
  return new HttpsError("invalid-argument", message);
}

/** PERMISSION_DENIED: the values are well-formed but not plausible. */
export function denied(message: string): HttpsError {
  return new HttpsError("permission-denied", message);
}

export function requireObject(data: unknown): Fields {
  if (typeof data !== "object" || data === null || Array.isArray(data)) {
    throw invalid("The request data must be an object.");
  }
  return data as Fields;
}

export function requireString(data: Fields, field: string): string {
  const value = data[field];
  if (typeof value !== "string") {
    throw invalid(`"${field}" must be a string.`);
  }
  return value;
}

/** A whole number. Negative values pass here and are rejected by the range checks. */
export function requireInt(data: Fields, field: string): number {
  const value = data[field];
  if (typeof value !== "number" || !Number.isSafeInteger(value)) {
    throw invalid(`"${field}" must be an integer.`);
  }
  return value;
}

/** Any JSON number. `1e400` parses to Infinity, which the range checks reject. */
export function requireNumber(data: Fields, field: string): number {
  const value = data[field];
  if (typeof value !== "number" || Number.isNaN(value)) {
    throw invalid(`"${field}" must be a number.`);
  }
  return value;
}

export function requireArray(data: Fields, field: string): unknown[] {
  const value = data[field];
  if (!Array.isArray(value)) {
    throw invalid(`"${field}" must be an array.`);
  }
  return value;
}

/** A string, or null when the field is missing or null. */
export function optionalString(data: Fields, field: string): string | null {
  return data[field] === undefined || data[field] === null ? null : requireString(data, field);
}

/** A whole number, or null when the field is missing or null. */
export function optionalInt(data: Fields, field: string): number | null {
  return data[field] === undefined || data[field] === null ? null : requireInt(data, field);
}

/** `version` and `character_id` of `start` and `scores`. */
export function requireId(data: Fields, field: string): string {
  const value = requireString(data, field);
  if (!ID_PATTERN.test(value)) {
    throw invalid(`"${field}" must be 1 to 32 characters of A-Z, a-z, 0-9, ".", "_" or "-".`);
  }
  return value;
}
