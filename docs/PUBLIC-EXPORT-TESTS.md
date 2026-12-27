# Public export verification | 2026-12-27

Tests were repeated against the sanitized source snapshot (not against the original installed user app).

| Check | Result |
| --- | --- |
| Swift Package Debug | 221/221 passed, no failures |
| Swift Package Release | 221/221 passed, no failures |
| macOS Release unsigned build | PASS |
| iOS Simulator Debug unsigned build | PASS |
| Public export file review | Current app, project metadata, package, scripts, tests and sanitized evidence only |

No real-device installation, personal credentials or data were used for this export verification. The live app was not changed. The source export retains the fixed-date example curriculum and associated tests; the production user's private records are not part of them. No signed binaries or personal backups are included.
