#!/usr/bin/env bash
# supervisor.sh — keeps watcher.py alive for the whole 7-day window.
#   PAUSE file  -> watcher exits 0, supervisor waits (no backoff growth)
#   exit 42     -> 7-day window expired -> supervisor exits permanently
#   exit 3      -> session missing/dead -> retry every 30 s (login in progress)
#   exit 4      -> duplicate instance   -> retry every 30 s
#   other       -> true crash -> backoff 30 s doubling up to 600 s
# With W_INSTANCE_DIR set this supervises a per-account INSTANCE (panel
# «اکانت‌ها»): pid/state/pause/catchup/log all live inside the instance dir.
set -u
cd "$(dirname "$0")" || exit 1
PY="${WATCHER_PY:-}"
if [[ -z "$PY" ]]; then
  if [[ -x "$HOME/.venv/bin/python" ]]; then
    PY="$HOME/.venv/bin/python"
  else
    PY="$(command -v python3 || true)"
  fi
fi
if [[ -z "$PY" || ! -x "$PY" ]]; then
  echo "ERROR: python3 not found; set WATCHER_PY=/path/to/python" >&2
  exit 1
fi

# Auto-load TELEGRAM_PROXY from ~/my-project/.secrets/tg.env (if not set)
if [ -z "${TELEGRAM_PROXY:-}" ]; then
  TG_ENV="$HOME/my-project/.secrets/tg.env"
  if [ -f "$TG_ENV" ]; then
    TELEGRAM_PROXY=$(grep "^TELEGRAM_PROXY=" "$TG_ENV" 2>/dev/null | cut -d= -f2- | tr -d "'\"" || echo "")
    export TELEGRAM_PROXY
  fi
fi

INST="${W_INSTANCE_DIR:-}"
if [ -n "$INST" ]; then
  PIDFILE="$INST/supervisor.pid"
  STFILE="$INST/state.json"
  PAUSEFILE="$INST/PAUSE"
  CATCHFILE="$INST/catchup.txt"
  OUTLOG="$INST/wstdout.log"
  WARGS="--instance"
else
  PIDFILE="supervisor.pid"
  STFILE="state.json"
  PAUSEFILE="PAUSE"
  CATCHFILE="catchup.txt"
  OUTLOG="wstdout.log"
  WARGS=""
fi
echo $$ > "$PIDFILE"
backoff=5

is_expired() {
  "$PY" - "$STFILE" <<'EOF'
import json, time, sys
try:
    s = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(1)
sys.exit(0 if time.time() > s.get("window_end", 0) else 1)
EOF
}

while true; do
  if [ -f "$PAUSEFILE" ]; then
    sleep 5
    backoff=5
    continue
  fi
  if is_expired; then
    echo "[supervisor] 7-day window expired — permanent exit"
    rm -f "$PIDFILE"
    exit 0
  fi
  "$PY" watcher.py $WARGS --catchup-minutes "$(cat "$CATCHFILE" 2>/dev/null || echo 15)" >> "$OUTLOG" 2>&1
  rc=$?
  case $rc in
    0)  echo "[supervisor] watcher paused-exited (rc=0); holding"
        backoff=5 ;;
    42) echo "[supervisor] watcher expired (rc=42); permanent exit"
        rm -f "$PIDFILE"; exit 0 ;;
    3|4) echo "[supervisor] watcher rc=$rc (session/duplicate); retry in 30s"
        sleep 30; backoff=5; continue ;;
    *)  echo "[supervisor] watcher crashed rc=$rc; backoff ${backoff}s"
        backoff=$((backoff * 2)); [ "$backoff" -gt 600 ] && backoff=600 ;;
  esac
  sleep "$backoff"
done
