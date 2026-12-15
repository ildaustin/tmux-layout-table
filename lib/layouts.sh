#!/usr/bin/env bash
# shellcheck shell=bash
# Shared helpers for reading config/layouts.json and planning tmux sessions.
# Sourced by bin/tmux-up and by the scripts under tests/.

LAYOUTS_DEFAULT_CONFIG="${LAYOUTS_DEFAULT_CONFIG:-config/layouts.json}"

layouts_die() {
  printf 'tmux-up: %s\n' "$1" >&2
  return "${2:-2}"
}

layouts_config_path() {
  if [ -n "${1:-}" ]; then
    printf '%s\n' "$1"
    return 0
  fi
  printf '%s\n' "$LAYOUTS_DEFAULT_CONFIG"
}

layouts_python() {
  if ! command -v python3 >/dev/null 2>&1; then
    layouts_die "python3 is required to read the layout table" 3
    return 3
  fi
  python3 "$@"
}

layouts_validate_file() {
  local path
  path="$(layouts_config_path "${1:-}")"
  if [ ! -f "$path" ]; then
    layouts_die "missing layout table: $path" 4
    return 4
  fi
  layouts_python - "$path" <<'PY'
import json
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
except OSError as exc:
    print(f"cannot read {path}: {exc}", file=sys.stderr)
    raise SystemExit(4)
except json.JSONDecodeError as exc:
    print(f"invalid json in {path}: {exc}", file=sys.stderr)
    raise SystemExit(5)

layouts = data.get("layouts")
if not isinstance(layouts, dict) or not layouts:
    print("layout table defines no layouts", file=sys.stderr)
    raise SystemExit(6)

for name, body in sorted(layouts.items()):
    if not isinstance(body, dict):
        print(f"layout {name} is not an object", file=sys.stderr)
        raise SystemExit(6)
    windows = body.get("windows")
    if not isinstance(windows, list) or not windows:
        print(f"layout {name} lists no windows", file=sys.stderr)
        raise SystemExit(6)
    for window in windows:
        if not isinstance(window, dict) or "name" not in window:
            print(f"layout {name} has an unnamed window", file=sys.stderr)
            raise SystemExit(6)

print(f"ok: {len(layouts)} layouts")
PY
}

layouts_list() {
  local path
  path="$(layouts_config_path "${1:-}")"
  layouts_python - "$path" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    data = json.load(handle)
for name in sorted(data["layouts"]):
    print(name)
PY
}

layout_exists() {
  local name path
  name="${1:-}"
  path="$(layouts_config_path "${2:-}")"
  [ -n "$name" ] || return 1
  layouts_list "$path" | grep -qx -- "$name"
}

layout_field() {
  local name field path
  name="$1"
  field="$2"
  path="$(layouts_config_path "${3:-}")"
  layouts_python - "$path" "$name" "$field" <<'PY'
import json
import sys

path, name, field = sys.argv[1:4]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)
print(data["layouts"][name].get(field, ""))
PY
}

layout_session() {
  local name value
  name="$1"
  value="$(layout_field "$name" session "${2:-}")"
  if [ -z "$value" ]; then
    value="$name"
  fi
  printf '%s\n' "$value"
}

layout_windows() {
  local name path
  name="$1"
  path="$(layouts_config_path "${2:-}")"
  layouts_python - "$path" "$name" <<'PY'
import json
import sys

path, name = sys.argv[1:3]
with open(path, encoding="utf-8") as handle:
    data = json.load(handle)
for window in data["layouts"][name]["windows"]:
    print("{}\t{}".format(window["name"], window.get("command", "")))
PY
}

layout_plan() {
  local name config session index window command
  name="$1"
  config="${2:-}"
  session="$(layout_session "$name" "$config")"
  index=1
  printf 'has-session -t %s\n' "$session"
  printf 'new-session -d -s %s -n main\n' "$session"
  layout_windows "$name" "$config" | while IFS=$'\t' read -r window command; do
    [ -n "$window" ] || continue
    if [ "$index" -eq 1 ]; then
      printf 'rename-window -t %s:1 %s\n' "$session" "$window"
    else
      printf 'new-window -t %s:%s -n %s\n' "$session" "$index" "$window"
    fi
    if [ -n "$command" ]; then
      printf 'send-keys -t %s:%s %s C-m\n' "$session" "$index" "$command"
    fi
    index=$((index + 1))
  done
  printf 'select-window -t %s:1\n' "$session"
}
