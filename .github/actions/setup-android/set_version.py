#!/usr/bin/env python3
"""Set version/code and version/name of one export preset in export_presets.cfg.

usage: set_version.py <export_presets.cfg> <preset name> <version code> <version name>

Godot has no command-line option for these, so CI writes them into the
checked-out file before exporting. The file is edited line by line to keep the
rest of it exactly as Godot wrote it.
"""
import re
import sys

MAX_VERSION_CODE = 2100000000  # Google Play's upper limit


def main():
    path, preset, code, name = sys.argv[1:5]
    if not re.fullmatch(r"[1-9][0-9]*", code) or int(code) > MAX_VERSION_CODE:
        sys.exit(f"invalid version code {code!r}: use a whole number from 1 to {MAX_VERSION_CODE}")
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+_-]*", name):
        sys.exit(f"invalid version name {name!r}: use letters, digits and . + _ -")

    with open(path, encoding="utf-8") as f:
        lines = f.read().split("\n")

    # Find the [preset.N] section whose name matches, then its [preset.N.options].
    section, options = None, None
    for line in lines:
        if line.startswith("["):
            section = line
        elif section and re.fullmatch(r"\[preset\.\d+\]", section) and line == f'name="{preset}"':
            options = section[:-1] + ".options]"
            break
    if options is None or options not in lines:
        sys.exit(f"export preset {preset!r} (or its options section) not found in {path}")

    values = {"version/code": code, "version/name": f'"{name}"'}
    start = lines.index(options) + 1
    end = next((i for i in range(start, len(lines)) if lines[i].startswith("[")), len(lines))
    for i in range(start, end):
        key = lines[i].split("=", 1)[0]
        if key in values:
            lines[i] = f"{key}={values.pop(key)}"
    # Keys the preset does not list yet go at the end of its options.
    while end > start and lines[end - 1] == "":
        end -= 1
    for key, value in values.items():
        lines.insert(end, f"{key}={value}")
        end += 1

    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"{preset}: version/code={code} version/name={name}")


if __name__ == "__main__":
    main()
