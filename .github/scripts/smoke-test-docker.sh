#!/usr/bin/env bash

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <ci-environment-file>" >&2
    exit 1
fi

ENV_FILE="$1"
BASE_URL="http://127.0.0.1:18080"

COMPOSE=(
    docker compose
    --env-file "$ENV_FILE"
    --project-name beenaround-ci
)

echo "========================================"
echo "BeenAround Docker smoke tests"
echo "========================================"

echo
echo "[1/6] Checking API health through Nginx..."

curl \
    --fail \
    --silent \
    --show-error \
    --retry 30 \
    --retry-connrefused \
    --retry-delay 2 \
    --max-time 10 \
    "$BASE_URL/api/v1/health" |
    python3 -c '
import json
import sys

response = json.load(sys.stdin)

if response != {"status": "healthy"}:
    raise SystemExit(f"Unexpected health response: {response}")

print("API health: OK")
'

echo
echo "[2/6] Checking initial setup status..."

curl \
    --fail \
    --silent \
    --show-error \
    --max-time 10 \
    "$BASE_URL/api/v1/setup/status" |
    python3 -c '
import json
import sys

response = json.load(sys.stdin)

if response != {"setup_required": True}:
    raise SystemExit(f"Unexpected setup response: {response}")

print("Initial setup status: OK")
'

echo
echo "[3/6] Checking Flutter Web entry point..."

HTML="$(curl \
    --fail \
    --silent \
    --show-error \
    --max-time 10 \
    "$BASE_URL/")"

if [[ "$HTML" != *"flutter_bootstrap.js"* ]]; then
    echo "Flutter bootstrap reference not found in HTML." >&2
    exit 1
fi

echo "Flutter Web entry point: OK"

echo
echo "[4/6] Checking Flutter Web assets..."

for asset in flutter_bootstrap.js main.dart.js; do
    curl \
        --fail \
        --silent \
        --show-error \
        --max-time 60 \
        "$BASE_URL/$asset" |
        python3 -c '
import sys

payload = sys.stdin.buffer.read()

if not payload.strip():
    raise SystemExit("Empty JavaScript asset.")

if payload.lstrip().lower().startswith((b"<!doctype html", b"<html")):
    raise SystemExit("Received HTML instead of JavaScript.")
'

    echo "$asset: OK"
done

echo
echo "[5/6] Checking SPA routing fallback..."

FALLBACK_HTML="$(curl \
    --fail \
    --silent \
    --show-error \
    --max-time 10 \
    "$BASE_URL/ci-smoke-test-route")"

if [[ "$FALLBACK_HTML" != "$HTML" ]]; then
    echo "SPA fallback did not return the application entry point." >&2
    exit 1
fi

echo "SPA routing fallback: OK"

echo
echo "[6/6] Checking database and reference catalogs..."

"${COMPOSE[@]}" exec -T beenaround-api python - <<'PY'
import sqlite3

connection = sqlite3.connect(
    "file:/data/beenaround.db?mode=ro",
    uri=True,
)

try:
    integrity = connection.execute(
        "PRAGMA integrity_check"
    ).fetchall()

    if integrity != [("ok",)]:
        raise SystemExit(f"Database integrity check failed: {integrity}")

    foreign_key_violations = connection.execute(
        "PRAGMA foreign_key_check"
    ).fetchall()

    if foreign_key_violations:
        raise SystemExit(
            f"Foreign key violations: {foreign_key_violations}"
        )

    counts = {}

    for table in ("countries", "cities", "airports", "airlines", "users"):
        counts[table] = connection.execute(
            f"SELECT COUNT(*) FROM {table}"
        ).fetchone()[0]

    for table, count in counts.items():
        print(f"{table}: {count}")

    if counts["countries"] <= 0:
        raise SystemExit("Country catalog is empty.")

    if counts["cities"] <= 0:
        raise SystemExit("City catalog is empty.")

    if counts["airports"] != 2:
        raise SystemExit("Unexpected synthetic airport count.")

    if counts["airlines"] != 1:
        raise SystemExit("Unexpected synthetic airline count.")

    if counts["users"] != 0:
        raise SystemExit("The CI database must not contain users.")

    print("Database integrity: OK")
    print("Foreign key integrity: OK")
    print("Reference catalogs: OK")

finally:
    connection.close()
PY

echo
echo "========================================"
echo "All Docker smoke tests passed."
echo "========================================"