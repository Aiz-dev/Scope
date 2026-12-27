> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 独立再検収　2026-12-26　JST

判定担当は [agent role]。統括が返却内容と証拠を照合して保存。設計は [agent role]、日課と単発は [agent role]、学習は [agent role]、計画同期は [agent role]。統括が削除・復元、画面と保存の統合、同期中断時の保護を担当。独立Verifierは修正を行わず、実装、参照資料、合成試験、入力ハッシュと出力を読み取りで照合。本人の記録や通常版を起動しての手動検査は行っていない。

| 差し戻し | 対応と実測 | 6914d63eでの判定 |
|---|---|---|
| 復元と再初期化の世代衝突 | 全体復元を独立した世代に隔離。再初期化した相手と計画が混ざらない | 合格 |
| 削除名への改名による過去タスク復活 | 旧名への改名時も過去ログは履歴として扱う | 合格 |
| 支援・解答参照・未実行の誤加算 | 本人の能力判定の根拠から除外。[再現](learning-attribution-red.log) | 合格 |
| U01初回題名と記録後の重複 | [修正前7箇所失敗](transfer-fix-red.log)。既定題名、改題、タブ間、翌日で同じIDを維持。本人入力の第2回は区別。[関連43件](transfer-fix-green.log) | 合格 |
| 復旧不能時の計画同期 | [修正前14箇所失敗](sync-recovery-red.log)。破損した中断記録と新管理ファイル・旧設定で、既存リスナーへの一覧・取得・書込と能動同期を拒否。復旧後は読み書き可能。[関連31件](sync-recovery-green.log)。別窓への通知はソース確認 | 合格 |

初回修正後の [2d507f3d](returned-2d507f3d/production.sha256) は下2件により不採用。最終版 [6914d63e](../production.sha256) は63ファイルとSwiftPMおよび3SDKの入力一致、1.0（33）の各ビルド成功。追加4試験を含め、Debug・Releaseとも既存LANを除く162件合格。**全件試験は両構成とも168件中164成功、3失敗、1スキップ**。Build 32でも同じ4件が未合格。署名検証はSimulator向けのみ。正式署名、実画面、実機間通信、導入は保留。再現結果は [集計](audit.log) と [検収記録](../RESULTS.md) を参照。
