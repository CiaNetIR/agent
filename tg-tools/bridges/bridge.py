#!/usr/bin/env python3
"""Reply bridge for Rubika, and a stay-alive lock for WhatsApp/Instagram webhooks."""
import json
import os
import sys
import time
import urllib.request
from pathlib import Path

inst = Path(sys.argv[1])
cfg = json.loads((inst / "config.json").read_text(encoding="utf-8"))
env = {}
for line in (inst / "env").read_text(encoding="utf-8").splitlines():
    if "=" in line and not line.startswith("#"):
        key, value = line.split("=", 1)
        env[key] = value

platform = cfg.get("platform") or ""
(inst / "watcher.lock").write_text(str(os.getpid()))
(inst / "supervisor.pid").write_text(str(os.getpid()))


def log(event, **extra):
    rec = {"ts": time.strftime("%Y-%m-%dT%H:%M:%S"), "event": event, **extra}
    with (inst / "wlog.jsonl").open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(rec, ensure_ascii=False) + "\n")


def answer(text):
    persona = str(cfg.get("persona") or "").strip().splitlines()
    lead = persona[0][:220] if persona else "سلام. ایجنت CiaNet روشن است."
    snippet = " ".join(str(text or "").split())[:160]
    return f"{lead}\nپیام‌ات رسید: {snippet}" if snippet else lead


def post(url, payload, headers=None):
    data = json.dumps(payload).encode()
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json", **(headers or {})})
    with urllib.request.urlopen(req, timeout=40) as res:
        return json.loads(res.read().decode() or "{}")


def messages(node):
    if isinstance(node, dict):
        if node.get("chat_id") and (node.get("text") or node.get("message")):
            text = node.get("text")
            if isinstance(node.get("message"), dict):
                text = text or node["message"].get("text")
            yield str(node["chat_id"]), str(text or "")
        for value in node.values():
            yield from messages(value)
    elif isinstance(node, list):
        for value in node:
            yield from messages(value)


def rubika():
    token = env.get("RUBIKA_TOKEN", "")
    offset = ""
    state_path = inst / "state.json"
    if state_path.exists():
        offset = str(json.loads(state_path.read_text(encoding="utf-8")).get("offset_id") or "")
    while not (inst / "PAUSE").exists():
        body = {"limit": 20}
        if offset:
            body["offset_id"] = offset
        try:
            data = post(f"https://botapi.rubika.ir/v3/{token}/getUpdates", body)
        except Exception as exc:
            log("llm_fail", err=str(exc)[:140])
            time.sleep(5)
            continue
        nxt = data.get("next_offset_id") or data.get("data", {}).get("next_offset_id") or ""
        bag = data.get("updates") or data.get("data", {}).get("updates") or data
        for chat_id, text in messages(bag):
            try:
                post(
                    f"https://botapi.rubika.ir/v3/{token}/sendMessage",
                    {"chat_id": chat_id, "text": answer(text)},
                )
                log("reply", text=text[:80])
            except Exception as exc:
                log("llm_fail", err=str(exc)[:140])
        if nxt:
            offset = str(nxt)
            state_path.write_text(json.dumps({"offset_id": offset, "mode": "rubika"}), encoding="utf-8")
        time.sleep(3)


def wait_webhook():
    log("bridge_wait_webhook", platform=platform)
    while not (inst / "PAUSE").exists():
        time.sleep(15)


try:
    log("bridge_start", platform=platform)
    if platform == "rubika":
        rubika()
    elif platform in ("whatsapp", "instagram"):
        wait_webhook()
    else:
        log("fatal", err="platform")
finally:
    for name in ("watcher.lock", "supervisor.pid"):
        try:
            (inst / name).unlink()
        except FileNotFoundError:
            pass
