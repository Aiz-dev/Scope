> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope FOLD＋LIGHT Dot再検収
2026-12-27 JST / v6.0 Build 36 / cbdf8044
- ZIP・受領262ファイル・候補72ソースのSHA-256一致。Mac現行68ファイル一致、iPhone基準との差は前回Mac cold-launch修正のみ。正式FOLD原画同一。
- Mac隔離GUIを完全終了後2回起動、PID 52491/52503。動画185/168フレームを再検査し折り畳み、完成形、認証へのフェードを目視。背景→active時の実装は維持。
- iPhone専用の使い捨て17e Simulator、PID 53930/54022の初回・再起動。録画170/157フレームを再検査し折り畳み、光、静止、認証への切替を目視。タップ再試験PASS（撮影間隔591ms）。
- 自動試験221件×Debug/Release＝442実行合格、失敗0・スキップ0。状態27条件、時間142条件合格。
- Mac/iPhone正式署名ビルド成功、既存と同一ID・version 6.0/build 36・entitlements。iPhone profile 12/31 18:22:31 JSTまで、対象端末登録済。
- 通常版・実データ未変更。実機更新は本人承認後にバックアップし実施。
- Dot独立Simulator UI試験: 初回設定・ロック・再ログイン・メモ保存/完全終了後復元・FOLDヘッダー合格、使い捨てSimulator破棄済み。低減・再ロックは元の独立検収録画/ログを照合。
