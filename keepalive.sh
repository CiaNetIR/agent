#!/usr/bin/env bash
# CiaNet keepalive daemon — repo copy.
# The installers generate an equivalent $HOME-based copy on the server; this
# one is kept portable so it also works after a restore to any user's home.
export PATH="$HOME/.bun/bin:$PATH"
LOG="$HOME/keepalive.log"
say() { echo "[$(date '+%F %T')] $*" >> "$LOG"; }

say "keepalive started (pid $$)"
while true; do
  if ! curl -s -m 6 -o /dev/null http://localhost:3000/; then
    say "panel down — restarting..."
    pkill -9 -f "next dev" 2>/dev/null || true
    pkill -9 -f "next-server" 2>/dev/null || true
    sleep 3
    rm -rf "$HOME/my-project/.next"
    setsid --fork bash -c 'cd "$HOME/my-project" && exec bun run dev' </dev/null >/dev/null 2>&1
  fi
  curl -s -m 5 http://localhost:3004/healthz >/dev/null 2>&1 || \
    bash "$HOME/my-project/mini-services/agent/agent_ctl.sh" start >>"$LOG" 2>&1
  curl -s -m 5 -o /dev/null http://localhost:3001/ || \
    bash "$HOME/my-project/mini-services/terminal/term_ctl.sh" start >>"$LOG" 2>&1
  # Use watcher_ctl.sh so the one-session-one-client rule is respected.
  pgrep -f "watcher.py" >/dev/null || \
    (cd "$HOME/tg-tools/watcher" && bash watcher_ctl.sh start) >>"$LOG" 2>&1
  sleep 60
done
