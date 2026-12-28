# Milkyway IPC Protocol Specification (`v2`)

Socket path: `$MILKYWAY_BUS_SOCK` or `$XDG_RUNTIME_DIR/milkyway-shell.sock` (permissions `0600`).
Framing: Newline-delimited UTF-8 JSON (`\n` terminated).

## Operations (Request -> Response)
- `{"op":"ping","protocol":2}` -> `{"ok":true,"protocol":2,"version":"8.0.0","runtime":"rust","uptime":...}`
- `{"op":"health"}` -> adapter readiness map (`daemon`, `telemetry`, `hyprland`)
- `{"op":"get","topic":"telemetry"}` -> authoritative state snapshot
- `{"op":"publish","topic":"style","data":{...},"merge":true,"waybar_signal":9}` -> merges & broadcasts
- `{"op":"telemetry","history":true}` -> latest sample + bounded CPU/RAM history ring buffer
- `{"op":"config_stage","patch":{"appearance":{"color_scheme":"light"}}}` -> validates without persisting
- `{"op":"config_apply"}` / `{"op":"config_cancel"}` / `{"op":"config_rollback"}` -> transactional commit/revert
- `{"op":"subscribe","topics":["telemetry","hypr"]}` -> streams `{"event":...,"ts":...,"data":...}` up to bounded queue (`64` messages/subscriber).
