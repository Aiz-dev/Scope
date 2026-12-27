# Scope | Verification history

[Development history](history/README.md) · [Prototype to Build 30](history/early.md) · [Candidates and deployments](history/releases.md) · [Test runs](history/tests.md) · [Evidence index](history/evidence.md)

This table tracks the original development candidates. Each result covers one configuration. Subsets and retries are reported separately. Candidate IDs distinguish revisions that share the same version and build number. The [public export](PUBLIC-EXPORT-TESTS.md) has its own test record.

| Candidate | Key change | Recorded result |
| --- | --- | --- |
| Build 30 baseline | Original device data and behavior | Debug/Release each 40 passed, 3 failed, 1 skipped in the isolated environment. Dot subsequently passed 44/44 per configuration. |
| Scope Lab e51adb73 | Development-focused redesign | Each configuration had 111 passes including all 71 additions, 3 LAN failures and 1 skip. |
| Scope Lab 2652b49d | Motion and report save/retry | Each configuration had 111 passes including all 71 additions, 3 LAN failures and 1 skip. Dot passed 115/115 per configuration with local loopback. Physical-device verification remained incomplete. |
| Build 31 b72e0314 | Production integration and data protection | 19/19 integration, 8/8 backup anomaly detection, 5/5 selection checks. 111 passed, 3 LAN failures, 1 skip per configuration. Dot passed 115/115 per configuration before the deployment hold. |
| Build 31 1c18638b | Dark palette | 115/115 per configuration. Installed on Mac only. |
| Build 32 c44d9fbb | Official /Λ mark | 115/115 per configuration. Installed on both platforms. |
| Build 33 6914d63e | Daily routines, projects, edit/restore | 164/168 passed per configuration (3 LAN failures, 1 skip). 162 non-LAN passed. Dot passed 168/168 per configuration before deployment. |
| Build 34 cdb5fb28 | Concrete next work, history editing | 193/197 passed including 29 new tests, with 3 LAN failures and 1 skip per configuration. Dot passed 197/197 per configuration but found a progress rollback in the simulator. Deployment was declined. |
| Build 35 6cdda08c | Prevent daily progress rollback | 204/208 passed per configuration including all 11 regression tests, with 3 LAN failures and 1 skip. Dot passed 208/208 per configuration and confirmed the progress fix in the simulator. |
| Build 36 99e5ac09 | Recover missing tasks and learning themes | 217/221 passed per configuration including all 13 regression tests, with 3 LAN failures and 1 skip. Dot passed 221/221 per configuration. |
| v6.0 Build 36 4719ba63 | 2-second startup animation | 221 tests passed per configuration. A Mac cold-launch defect surfaced after installation. |
| v6.0 Build 36 1e1b9285 | Mac background-to-active startup correction | Six isolated GUI cold starts succeeded. Dot checked two more and verified the Mac installation. 221 tests passed per configuration. The iPhone retained 4719ba63. |
| FOLD icon (Mac 29624c60, iPhone e5880279) | Approved matte blue logo | Asset-only platform builds, correct compiled icon verified. No additional code tests recorded. |
| v6.0 Build 36 cbdf8044 | FOLD + LIGHT startup and in-app logo | Independent 221/221 Debug and 221/221 Release, 27 scene conditions and 142 timing conditions. Cold starts were recorded in the Mac GUI and iPhone Simulator. Authentication and persistence were verified in the simulator. |

## Latest validated release

On December 27, 2026, both production apps were updated to cbdf8044 after independent verification and approval. The Mac production cold-start animation was observed. The iPhone installation and preservation of device data were verified. Touch input and animation on the physical iPhone remained unverified in that rollout. An isolated simulator verified initial authentication, re-login, storage and restart restoration. Personal test recordings, device identifiers, credentials, private logs and data snapshots are not published.

The public export is intentionally sanitized: signing team and personal login account are replaced. See the separate [public-export test results](PUBLIC-EXPORT-TESTS.md) for evidence about this repository itself.
