#!/usr/bin/env python3
"""Find install-*.sh files with pure-env config_add heredocs (r-cto-dev145 candidates).

Scans install-*.sh for `config_add` heredocs whose body contains only
`export KEY=VALUE` lines. Those are candidates to migrate to
`config_profile_no_script` per `r-cto-dev145-shell-config-no-script-profile`.

This is a LINT tool — it identifies; human review decides safety
(e.g. op:// URIs in values may require `op inject` plumbing that
must not go in `~/.profile`).

Usage:
    ./codemod-config-add-to-no-script.py install-*.sh
    ./codemod-config-add-to-no-script.py --strict install-*.sh

Exit code is 0 always (informational).
"""

import argparse
import re
import sys
from pathlib import Path

HEREDOC_RE = re.compile(
    r"config_add\s+(?P<target>\"?\S+\"?)?\s*<<-?[\'\"]?EOF\s*\n"
    r"(?P<body>(?:[^\n]*\n)*?)"
    r"\s*EOF\b",
    re.MULTILINE,
)


def classify(body: str, *, strict: bool = False) -> str | None:
    """Return 'pure-env', 'op-uri-allowed', 'op-uri', or None.

    Pure-env means every non-blank non-comment line is an `export` statement.
    op-uri means values contain `op://` (need `op inject` handling).
    """
    has_export = False
    has_op_uri = False
    for raw_line in body.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if "export " not in line:
            return None
        if "op://" in line:
            has_op_uri = True
        if "export " in line and "=" in line:
            has_export = True
    if not has_export:
        return None
    if strict and has_op_uri:
        return "op-uri"
    return "pure-env" if not has_op_uri else "op-uri-allowed"


def main() -> None:
    """Scan files and print candidate sites."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--strict", action="store_true")
    ap.add_argument("files", nargs="+")
    args = ap.parse_args()

    n_pure = 0
    n_opuri = 0
    for f in args.files:
        try:
            s = Path(f).read_text()
        except OSError as e:
            sys.stderr.write(f"skip {f}: {e}\n")
            continue
        for m in HEREDOC_RE.finditer(s):
            target = m.group("target") or "$(config_profile)"
            kind = classify(m.group("body"), strict=args.strict)
            if kind == "pure-env":
                sys.stdout.write(
                    f"{f}: PURE-ENV -> config_profile_no_script "
                    f"(target was {target})\n",
                )
                n_pure += 1
            elif kind == "op-uri":
                sys.stdout.write(
                    f"{f}: OP-URI -> keep or split "
                    f"(op:// in values; target was {target})\n",
                )
                n_opuri += 1
    sys.stderr.write(f"\nFound: {n_pure} pure-env, {n_opuri} op-uri candidates\n")


if __name__ == "__main__":
    main()
