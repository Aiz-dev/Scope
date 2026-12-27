> 当時の開発・検証記録の公開用抜粋。個人情報と環境固有の情報は省略。〔 〕は公開版に収録していない資料への参照。後続の判定は[履歴索引](../../history/README.md)を参照。

# Dot Build 31 本番移行前再検査
2026-12-26 20:45 JST
対象: b72e0314 / 53 source files verified.
Debug, Release: each 115/115, LAN each 6/6; logs retained.
Existing Mac Build 30 signature successful; iPhone 14 installed Build 30 and app container accessible.
Recheck.py initially flagged signed iOS validation due to the display format of codesign entitlements (non-XML). Independently verified with --xml, valid team/application ID, device provisioned, and strict signature.
Mac 31 signature verified
iPhone 31 team and profile match at the time of verification
Rollback-iPhone 30 team and profile match at the time of verification
A provisional copy was retained privately. Backup is not a device-wide encrypted backup and not confirmed quiescent.
STOP before installation: user must confirm old app authentication on both devices, close apps, and provide encrypted local device backup; refresh stopping-point backup. No original application, source, data, settings or credential changed. Real device launch, saved data verification, sync not tested.
