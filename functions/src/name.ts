import { DEFAULT_NAME, NAME_MAX_CODE_POINTS } from "./config";

// Control, format (zero-width, bidi overrides), surrogate, private-use and unassigned code points.
const INVISIBLE = /\p{C}/gu;
const WHITESPACE = /\s+/gu;
const SINGLE_WHITESPACE = /^\s$/u;

/**
 * Cleans a player name: control and format characters are removed (control whitespace such as
 * tabs and line breaks becomes a space), runs of whitespace collapse to one space, the result is
 * trimmed and cut to 20 code points. An empty result becomes "Anonymous Nut".
 */
export function cleanName(raw: string): string {
  const cleaned = raw
    .normalize("NFC")
    .replace(INVISIBLE, (ch) => (SINGLE_WHITESPACE.test(ch) ? " " : ""))
    .replace(WHITESPACE, " ")
    .trim();
  const limited = Array.from(cleaned).slice(0, NAME_MAX_CODE_POINTS).join("").trimEnd();
  return limited === "" ? DEFAULT_NAME : limited;
}
