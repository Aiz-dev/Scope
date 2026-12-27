> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Dot Build 31 本番移行前再検査
2026-12-26 20:45 JST
対象: b72e0314 / 53 source files verified.
Debug, Release: each 115/115, LAN each 6/6; logs retained.
Existing Mac Build 30 signature successful; iPhone 14 installed Build 30 and app container accessible.
Recheck.py initially flagged signed iOS validation due to the display format of codesign entitlements (non-XML). Independently verified with --xml, valid team/application ID, device provisioned, and strict signature.
Mac 31 signature verified
iPhone 31 team and profile match; expires 2026-12-31 09:22:31 UTC
Rollback-iPhone 30 team and profile match; expires 2026-12-31 09:22:31 UTC
iPhone Scope Documents and Library provisional copy, 105 files/10,309,511 bytes. Stored in Scope/.Scope-iPhone-backup-20261226-204441.noindex; no password in report. Backup is not a device-wide encrypted backup and not confirmed quiescent.
STOP before installation: user must confirm old app authentication on both devices, close apps, and provide encrypted local device backup; refresh stopping-point backup. No original application, source, data, settings or credential changed. Real device launch, saved data verification, sync not tested.
