#!/usr/bin/env python3
"""Playwright smoke test for AI sidecar UIs.

Usage:
    check-ai-ui.py [--port PORT] [--service NAME] [--url URL] [--selector CSS]
                   [--timeout MS] [--screenshot DIR]

Exits 0 if the selector is found within timeout, 1 on failure.
Saves a screenshot to --screenshot dir on failure.

Default services (checked when no --service given):
  litellm   http://localhost:4000/ui/login   input[name="username"]
  mlflow    http://localhost:5001             .mlflow-Logo, [data-testid="logo"]
"""

import argparse
import os
import sys
import time
from pathlib import Path

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
parser = argparse.ArgumentParser(description="Playwright UI smoke test")
parser.add_argument("--port", type=int)
parser.add_argument("--service", default="")
parser.add_argument("--url", default="")
parser.add_argument("--selector", default="")
parser.add_argument("--timeout", type=int, default=15_000, help="ms")
parser.add_argument("--screenshot", default="/tmp", help="dir for failure screenshots")  # noqa: S108
args = parser.parse_args()

# ---------------------------------------------------------------------------
# Service registry
# ---------------------------------------------------------------------------
SERVICES = {
    "litellm": {
        "url": f"http://localhost:{os.environ.get('LITELLM_PORT', '4000')}/ui/login",
        "selector": "input[name='username'], input[type='email'], form",
        "label": "LiteLLM Admin UI",
    },
    "mlflow": {
        "url": f"http://localhost:{os.environ.get('MLFLOW_PORT', '5001')}",
        "selector": ".mlflow-Logo, [data-testid='logo'], nav, .navbar",
        "label": "MLflow UI",
    },
}

# Build list of checks
if args.service:
    if args.service not in SERVICES and not args.url:
        print(f"✗ Unknown service '{args.service}' and no --url given", file=sys.stderr)
        sys.exit(1)
    if args.url:
        checks = [
            {
                "name": args.service,
                "url": args.url,
                "selector": args.selector or "body",
                "label": args.service,
            },
        ]
    else:
        checks = [{"name": args.service, **SERVICES[args.service]}]
elif args.url:
    checks = [
        {
            "name": "custom",
            "url": args.url,
            "selector": args.selector or "body",
            "label": args.url,
        },
    ]
else:
    checks = [{"name": k, **v} for k, v in SERVICES.items()]

# ---------------------------------------------------------------------------
# Run checks
# ---------------------------------------------------------------------------
try:
    from playwright.sync_api import TimeoutError as PWTimeout
    from playwright.sync_api import sync_playwright
except ImportError:
    print(
        "✗ playwright not installed — run:"
        " pip install playwright && playwright install chromium",
        file=sys.stderr,
    )
    sys.exit(2)

failures = []

with sync_playwright() as pw:
    browser = pw.chromium.launch(headless=True)
    for check in checks:
        page = browser.new_page()
        label = check["label"]
        url = check["url"]
        selector = check["selector"]
        try:
            page.goto(url, timeout=args.timeout, wait_until="domcontentloaded")
            page.wait_for_selector(selector, timeout=args.timeout)
            print(f"  ✓ {label} ({url})")
        except PWTimeout:
            shot = (
                Path(args.screenshot)
                / f"check-ai-ui-{check['name']}-{int(time.time())}.png"
            )
            try:
                page.screenshot(path=str(shot))
                print(
                    f"  ✗ {label} — selector '{selector}'"
                    f" not found within {args.timeout}ms",
                    file=sys.stderr,
                )
                print(f"    screenshot: {shot}", file=sys.stderr)
            except Exception:
                print(f"  ✗ {label} — timed out (screenshot failed)", file=sys.stderr)
            failures.append(check["name"])
        except Exception as exc:
            print(f"  ✗ {label} — {exc}", file=sys.stderr)
            failures.append(check["name"])
        finally:
            page.close()
    browser.close()

if failures:
    print(
        f"\n✗ {len(failures)} UI check(s) failed: {', '.join(failures)}",
        file=sys.stderr,
    )
    sys.exit(1)

print(f"\n✓ all {len(checks)} UI check(s) passed")
sys.exit(0)
