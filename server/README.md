# server

This directory holds the **virtual** uv project used by the watcher's LLM
helpers plus the documented state snapshots (`SERVER-STATE.md`, `TODO`).

There is intentionally no `app/` package here: the live panel and agent are
Bun services under `../my-project/`, and the Python panel that once lived in
`CiaNet_v2.14.2_Patched/` was removed. `pyproject.toml` therefore declares no
console scripts; the `zai` CLI comes from the npm package
`z-ai-web-dev-sdk`, installed by `quick-install.sh` / `reinstall.sh`.

Python dependencies used by `../tg-tools/` are listed in
`../tg-tools/requirements.txt`.
