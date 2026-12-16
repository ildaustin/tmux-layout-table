#!/usr/bin/env bash
# shellcheck shell=bash
# Checks the layout helpers against a throwaway layout table.

set -u

here="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$here/.." && pwd)"
# shellcheck source=../lib/layouts.sh
. "$repo_root/lib/layouts.sh"

tmpdir="$(mktemp -d)"
cleanup() {
  rm -rf "$tmpdir"
}
trap cleanup EXIT

failures=0
check() {
  local label="$1"
  local expected="$2"
  local actual="$3"
  if [ "$expected" = "$actual" ]; then
    printf 'ok   %s\n' "$label"
  else
    printf 'fail %s (want %s, got %s)\n' "$label" "$expected" "$actual"
    failures=$((failures + 1))
  fi
}

fixture="$tmpdir/layouts.json"
cat >"$fixture" <<'JSON'
{
  "version": 1,
  "layouts": {
    "logs": {
      "session": "logs-dev",
      "windows": [
        { "name": "access", "command": "tail -F a.log" },
        { "name": "errors", "command": "" }
      ]
    },
    "review": {
      "windows": [
        { "name": "notes", "command": "" }
      ]
    }
  }
}
JSON

check "lists both layouts" "logs
review" "$(layouts_list "$fixture")"
check "logs layout exists" "yes" "$(layout_exists logs "$fixture" && printf yes || printf no)"
check "unknown layout is rejected" "no" "$(layout_exists nope "$fixture" && printf yes || printf no)"
check "session falls back to layout name" "review" "$(layout_session review "$fixture")"
check "session honours explicit value" "logs-dev" "$(layout_session logs "$fixture")"
check "first window is access" "access" "$(layout_windows logs "$fixture" | head -n 1 | cut -f1)"
check "second window is errors" "errors" "$(layout_windows logs "$fixture" | sed -n 2p | cut -f1)"
check "validation passes" "0" "$(layouts_validate_file "$fixture" >/dev/null 2>&1; printf '%s' "$?")"

printf '{ "layouts": {} }\n' >"$tmpdir/empty.json"
check "empty table fails validation" "6" "$(layouts_validate_file "$tmpdir/empty.json" >/dev/null 2>&1; printf '%s' "$?")"

printf 'not json\n' >"$tmpdir/bad.json"
check "bad json fails validation" "5" "$(layouts_validate_file "$tmpdir/bad.json" >/dev/null 2>&1; printf '%s' "$?")"

plan="$(layout_plan logs "$fixture")"
case "$plan" in
  *"new-window -t logs-dev:2 -n errors"*) check "plan adds second window" "yes" "yes" ;;
  *) check "plan adds second window" "yes" "no" ;;
esac

if [ "$failures" -ne 0 ]; then
  printf '%s checks failed\n' "$failures"
  exit 1
fi
printf 'all checks passed\n'
