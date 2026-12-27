> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope Build 31　通常版への移行計画
2026年12月26日 20時24分 JST　[全体計画](../PLAN-Scope-20261226-1716.md)　本人が通常版への移行とバックアップを明示承認。

## 設計と分担
1. Architectが通常版Build 30、[Simulator認証](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.md)合格の4bc22b48、[読み上げ修正](../iOS-Interaction-20261226-2005/changes.diff)の1acaa6c9を照合済み。認証・保存処理は両候補で同じ。直近の独立静的検査に通った1acaa6c9を採用。実端末上の再検収を残す。
2. 統括が通常版のアプリ、現在のソース、Application Support/DevPost全体と設定を別保管し、同じ時点で内容が揃っているか照合する。Keychainは同じアプリID・チーム・サービス・アカウント・アクセス属性を保ち、データを消去・再設定しない。端末固有の認証記録を別端末向けに輸出しない。本人の秘密情報は検収記録や配布物に含めない。
3. DeveloperがProduction-20261226-2024/Workspaceだけを実装。通常版のScope.app、local.devpost.notebook、既存のチーム・署名・保存先・手動Wi-Fi同期を維持。学習・開発・報告確認・メモ・モーション・読み上げ修正を統合する。通常版のデータ形式、未分類・日課、下書き復元を保護。旧版の署名と保存設定に戻せることを条件とする。将来の追加同期は未適用。
4. 失敗試験、実装、テストとビルド、独立Verifierの差分・認証・復元・同期照合、修正・再照合の順。通常版IDのプロセスを架空データ試験に使わない。実データの互換性試験は専用コピーで行い、結果は件数と一致・不一致に限る。
5. Mac・iPhoneで移行直前の停止時バックアップと再読込、同じID・チームの有効な署名、旧アプリへの復帰条件を確認。通常版に検証版や署名なし生成物を配布しない。本人の既存認証を保って更新し、通常ログイン、保持、保存、再起動、同期と差分ゼロを確認。iPhoneはアプリ削除や初期化を行わない。
6. 欠落や認証異常を検出したら反映と通信を停止。新版に入力された変更も退避してから旧アプリに戻す。データの復元が必要な場合は同じ時点のフォルダと設定を組にし、後から加えたファイルを混ぜない。復元後も再ログイン・件数・ファイル一致を確認。
