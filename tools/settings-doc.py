#!/usr/bin/env python3
"""docs/settings.md's table of HMG-API's own settings, from hmgapi.engine.CoreSettings.

  tools/settings-doc.py           writes the table between the settings-doc markers
  tools/settings-doc.py --check   exit 1 if the table isn't what CoreSettings says
"""
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOC = os.path.join(ROOT, "docs", "settings.md")
BEGIN = "<!-- settings-doc: begin"
END = "<!-- settings-doc: end -->"


def escape_html(s):
    parts = s.split("`")
    for i in range(0, len(parts), 2):
        parts[i] = parts[i].replace("<", "&lt;").replace(">", "&gt;")
    return "`".join(parts)


def table():
    with tempfile.TemporaryDirectory() as cp:
        subprocess.run(["sh", os.path.join(ROOT, "tools", "engine-classes.sh"), cp], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, cwd=ROOT)
        out = subprocess.run(["java", "-cp", cp, "hmgapi.engine.Engine", "settings-doc"], check=True,
                             capture_output=True, text=True, env=dict(os.environ, HMGAPI_HOST="1"))
    return escape_html(out.stdout.strip()) + "\n"


def main():
    check = sys.argv[1:] == ["--check"]
    if sys.argv[1:] and not check:
        sys.exit(__doc__)
    text = open(DOC, encoding="utf-8").read()
    b = text.index(BEGIN)
    b = text.index("\n", b) + 1
    e = text.index(END)
    new = text[:b] + table() + text[e:]
    if check:
        if new != text:
            print("docs/settings.md: HMG-API's settings table is out of date (tools/settings-doc.py)")
            sys.exit(1)
        print("docs/settings.md: settings table current")
        return
    if new != text:
        open(DOC, "w", encoding="utf-8").write(new)
        print("docs/settings.md: table written")


main()
