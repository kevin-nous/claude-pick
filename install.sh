#!/bin/sh
# Installs claude-pick and its usage refresher for this user.
#
#   ./install.sh               claude-pick and claude-pick-refresh in ~/.local/bin, refreshed every 5 minutes
#                              (a launchd job on macOS; elsewhere it prints a crontab line to add)
#   ./install.sh --herdr       also the usage panel for the Herdr app, and a claude-usage layout that shows it
#   ./install.sh --uninstall   remove everything this script added
#
# It never overwrites a file or folder that isn't its own: one of the same name is skipped and listed.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
SHARE=$HOME/.local/share/claude-pick
BIN=$HOME/.local/bin
LABEL=dev.claude-pick.refresh
PLIST=$HOME/Library/LaunchAgents/$LABEL.plist
LOG=$HOME/Library/Logs/claude-pick-refresh.log
APP=${HERDR_APP_HOME:-$HOME/.config/herdr-app}
MARKER=.claude-pick
HERDR=0
UNINSTALL=0
SKIPPED=0
for a in "$@"; do
  case "$a" in
    --herdr) HERDR=1 ;;
    --uninstall) UNINSTALL=1 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "unknown argument: $a" >&2; exit 2 ;;
  esac
done

say() { printf '%s\n' "$*"; }
command -v python3 >/dev/null 2>&1 || { say "python3 is needed (macOS: xcode-select --install)." >&2; exit 1; }
REAL_HOME=$(python3 -c 'import os, pwd; print(pwd.getpwuid(os.getuid()).pw_dir)')
MAC=0; [ "$(uname -s)" = Darwin ] && MAC=1

link() {
  if [ -L "$BIN/$1" ] && [ "$(readlink "$BIN/$1")" = "$SHARE/$2" ]; then :
  elif [ -e "$BIN/$1" ] || [ -L "$BIN/$1" ]; then say "SKIP ~/.local/bin/$1: something of that name is already there" >&2; SKIPPED=1
  else ln -s "$SHARE/$2" "$BIN/$1"; say "~/.local/bin/$1"; fi
}
unlink_ours() {
  if [ -L "$BIN/$1" ] && [ "$(readlink "$BIN/$1")" = "$SHARE/$2" ]; then rm "$BIN/$1"; say "removed ~/.local/bin/$1"; fi
}

if [ "$UNINSTALL" = 1 ]; then
  if [ -f "$PLIST" ]; then
    if [ "$HOME" = "$REAL_HOME" ]; then launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true; fi
    rm -f "$PLIST"; say "removed $PLIST"
  fi
  unlink_ours claude-pick claude-pick
  unlink_ours claude-pick-refresh refresh.py
  if [ -f "$SHARE/$MARKER" ]; then rm -rf "$SHARE"; fi
  if [ -f "$APP/mods/claude-usage/$MARKER" ]; then rm -rf "$APP/mods/claude-usage"; say "removed mods/claude-usage"; fi
  if [ -f "$APP/$MARKER-layout" ]; then
    rm -f "$APP/layouts/claude-usage.json" "$APP/$MARKER-layout"; say "removed layouts/claude-usage.json"
  fi
  say "Done. The usage cache in ~/.cache/claude-quota stays; delete it if you like."
  exit 0
fi

if [ -e "$SHARE" ] && [ ! -f "$SHARE/$MARKER" ]; then
  say "$SHARE is already there and isn't this script's: move it away and run this again." >&2; exit 3
fi
mkdir -p "$SHARE" "$BIN"
cp "$HERE/claude-pick" "$HERE/refresh.py" "$SHARE/"
: > "$SHARE/$MARKER"
chmod +x "$SHARE/claude-pick" "$SHARE/refresh.py"
say "$SHARE"
link claude-pick claude-pick
link claude-pick-refresh refresh.py
case ":$PATH:" in *":$BIN:"*) ;; *) say "~/.local/bin is not on your PATH: add it, or run $SHARE/claude-pick" >&2 ;; esac

if [ "$MAC" = 1 ]; then
  mkdir -p "$(dirname "$PLIST")" "$(dirname "$LOG")"
  PY3=$(command -v python3)
  cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>$PY3</string><string>$SHARE/refresh.py</string></array>
  <key>StartInterval</key><integer>300</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict>
</plist>
PL
  say "$PLIST"
  # launchctl acts on the logged-in user's session whatever HOME says: only load the job for the real home.
  if [ "$HOME" = "$REAL_HOME" ]; then
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
    if launchctl bootstrap "gui/$(id -u)" "$PLIST"; then say "launchd job $LABEL loaded (every 5 minutes)"
    else say "launchctl could not load $PLIST: run launchctl bootstrap gui/$(id -u) $PLIST" >&2; fi
  else
    say "launchd job not loaded: HOME is not your real home (a test install)"
  fi
else
  say "Not macOS: run the refresher every 5 minutes yourself, e.g. this crontab line (crontab -e):"
  say "  */5 * * * * python3 $SHARE/refresh.py"
fi
# On a real Mac install launchd's RunAtLoad has just run it.
if [ "$MAC" = 0 ] || [ "$HOME" != "$REAL_HOME" ]; then
  python3 "$SHARE/refresh.py" || say "the first refresh failed: run claude-pick-refresh to see why" >&2
fi

if [ "$HERDR" = 1 ]; then
  if [ ! -d "$APP" ]; then say "No Herdr app home at $APP: start Herdr once, or set HERDR_APP_HOME." >&2; exit 1; fi
  dst=$APP/mods/claude-usage
  if [ -e "$dst" ] && [ ! -f "$dst/$MARKER" ]; then
    say "SKIP mods/claude-usage and layouts/claude-usage.json: a mod of that name is already there" >&2; SKIPPED=1
  else
    rm -rf "$dst"; mkdir -p "$APP/mods"; cp -R "$HERE/herdr/mods/claude-usage" "$dst"; : > "$dst/$MARKER"
    say "mods/claude-usage"
    if command -v herdr-app >/dev/null 2>&1 && [ -S "$APP/herdr-app.sock" ]; then
      HERDR_APP_HOME=$APP herdr-app check "$dst" >/dev/null 2>&1 || say "  herdr-app check found a problem: run herdr-app check $dst" >&2
    fi
    python3 - "$APP/layouts" "$APP/$MARKER-layout" <<'PY' || SKIPPED=1
import json, os, sys
folder, mine = sys.argv[1], sys.argv[2]
src, out = os.path.join(folder, "main.json"), os.path.join(folder, "claude-usage.json")
if not os.path.exists(src):
    sys.exit("SKIP layouts/claude-usage.json: no layouts/main.json yet; start Herdr once and run this again")
if os.path.exists(out) and not os.path.exists(mine):
    sys.exit("SKIP layouts/claude-usage.json: a layout of that name is already there")
layout = json.load(open(src))
def walk(node):
    if isinstance(node, dict):
        kids = node.get("children")
        if isinstance(kids, list) and node.get("id") == "sidebar":
            at = next((i for i, k in enumerate(kids) if isinstance(k, dict) and k.get("id") == "sidebar-footer"), len(kids))
            if not any(isinstance(k, dict) and k.get("id") == "usage" for k in kids):
                kids.insert(at, {"id": "usage", "type": "block", "size": {"px": 112}, "content": {"mod": "claude-usage"}})
        for v in node.values():
            walk(v)
    elif isinstance(node, list):
        for v in node:
            walk(v)
walk(layout)
layout.pop("cloned_from", None)
with open(f"{out}.tmp{os.getpid()}", "w") as f:
    json.dump(layout, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(f"{out}.tmp{os.getpid()}", out)
open(mine, "w").close()
print("layouts/claude-usage.json: switch to it with ctrl-shift-l")
PY
  fi
fi

if [ "$SKIPPED" = 1 ]; then say "Some parts were skipped (listed above): rename or remove what is in the way and run again." >&2; exit 3; fi
exit 0
