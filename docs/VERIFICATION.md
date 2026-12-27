# Scope | Verification history

The following describes the actual historical candidate results during development. These are not a claim that this public export has been re-tested on every device. Counts are executions per configuration; overlapping subsets are not added. Candidate identifiers distinguish successive revisions with the same version/build number.

| Candidate | Key change | Recorded result |
| --- | --- | --- |
| Build 30 baseline | Original device data and behavior | Debug/Release each 40 passed, 3 failed, 1 skipped in the isolated environment. |
| Scope Lab e51adb73 | Development-focused redesign | 71 added tests passed in both configurations; 111 passed, 3 LAN failures, 1 skip per configuration. |
| Scope Lab 2652b49d | Motion and report save/retry | 71 added tests passed; same 3 LAN failures/1 skip. Actual-device verification then incomplete. |
| Build 31 b72e0314 | Production integration and data protection | 19/19 integration, 8/8 backup anomaly detection, 5/5 accessibility fixes; 111 passed, 3 LAN failures, 1 skip per configuration. |
| Build 32 | Brand and dark theme | Existing production baseline before routines redesign. |
| Build 33 6914d63e | Daily routines, projects, edit/restore | 164/168 passed per configuration (3 LAN failures, 1 skip); 162 non-LAN passed. |
| Build 34 cdb5fb28 | Concrete next work, history editing | 29 new tests passed; 191 non-LAN passed; 3 LAN failures and 1 skip reported. |
| Build 35 6cdda08c | Prevent daily progress rollback | 11 regression tests passed; 204/208 passed per configuration, 3 LAN failures, 1 skip. |
| Build 36 99e5ac09 | Recover missing tasks and learning themes | 13 regression tests passed; initial isolated check 217/221 passed. Independent recheck in a permitted environment: all 221 passed per configuration. |
| v6.0 Build 36 4719ba63 | 2-second startup animation | 221 tests passed per configuration; production Mac cold-launch defect later discovered. |
| v6.0 Build 36 1e1b9285 | Mac background-to-active startup correction | Six actual GUI cold starts succeeded; 221 tests passed per configuration. |
| FOLD icon | Approved matte blue logo | Asset-only platform builds, correct compiled icon verified; no additional code tests claimed. |
| v6.0 Build 36 cbdf8044 | FOLD + LIGHT startup and in-app logo | Independent 221/221 Debug and 221/221 Release, 27 scene conditions and 142 timing conditions. Mac GUI and iPhone Simulator cold start captures, authentication and persistence confirmed in isolated test environment. |

## Latest validated release

On December 27, 2026, both production apps were updated to cbdf8044 after independent verification and approval. The Mac production cold-start animation was observed. The iPhone installation and preservation of device data were verified; physical iPhone touch/animation perception was not independently tested in that rollout. An isolated simulator verified initial authentication, re-login, storage and restart restoration. Personal test recordings, device identifiers, credentials, private logs and data snapshots are not published.

The public export is intentionally sanitized: signing team and personal login account are replaced. See the separate public-export test results for evidence about this repository itself.
