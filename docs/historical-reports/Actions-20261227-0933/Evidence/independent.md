> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 独立再検収　Scope 1.0 Build 34

2026-12-27　最終判定者 `[agent role]`　判定と指摘履歴を統括が転記。設計は `[agent role]`、実装は `[agent role]`、`[agent role]` と統括。独立Verifierはソースを編集せず、通常版・実データへのアクセスなし。最終候補 `cdb5fb28b418553d7b784c69ab41e8d134cb8e71ad259cda2bce644c4566ff95`。

**総合判定は保留（BLOCKED）。Dotでの追加検収へ提出可。** 隔離して確認できた5項目は合格。A3.4とA3.7の解消前に通常版へ導入しない。

| 項目 | 判定 | 判定範囲と証拠 |
|---|---|---|
| A3.1 次の作業・繰越 | 合格 | 行動14件。本人の途中作業は翌日・休養明けも同一ID。完了後は本人が指定した後続だけ新ID。重複、休養中の単発・Agentic、旧案件由来の作業を含む。[別プロセス](restart.log)・[行動試験](../Workspace/Tests/PostCoreTests/StudyActionTests.swift) |
| A3.2 学習記録と保護 | 合格 | 履歴15件。元の根拠の訂正、別報告で採用した同じ値の保持、履修・理解・自力実装・復習・習熟の再計算。3幅で削除の取消、再要求、確定、復元。Macでテキスト入力後Return保存。[操作ログ](history-view-20261227-094927-90130.log)・[履歴試験](../Workspace/Tests/PostCoreTests/LearningHistoryTests.swift) |
| A3.3 画面と動きの設定 | 合格 | MacのSwiftUI隔離ホストで9枚、ホーム操作12枚、学習24枚を照合。320/390ptはmacOSの表示幅。[ホーム描画](preview-20261227-094713-88347.log)・[実操作](interaction-20261227-094732-88342.log) |
| A3.4 全件の成功 | 保留 | Debug・Releaseの各197件中193合格、LAN3失敗・1スキップ。[待受拒否](loopback.log)・[全件とLAN除外の両方](suite-status.log)。LAN除外は各191件合格、補助は各4件合格 |
| A3.5 ビルドと原本 | 合格 | 3SDKと検査の入力66件が一致。Mac Release・iPhone Debugは未署名。Simulatorのみ署名検査。通常版原本63件の前後照合ログ一致。[監査](audit.log) |
| A3.6 指摘の再検収 | 合格 | 2度の差戻しを修正し、設定画面も共通の保存時検査を通る。既存テストは変更なし。削除確認の再設計後は3幅で操作を再確認 |
| A3.7 実機と通信 | 保留 | 署名済み端末、実際のiOS、IME、認証・再起動、実通信、モーションの滑らかさは未確認。Mac編集シートの下端2ボタンは撮影画像でラベルを読めず、保存ボタンのマウス操作も未確認 |

## 差戻しと再確認

1. **3533ad2e**　[初回の両構成](initial/)で既存予定日の3箇所に不一致。学習の別入口とU01改題後の重複、旧案件で取消・復元すると表示行と編集IDがずれる経路、完了済みの再追加時の成功通知、開発提案の残留をソースで指摘。作業を所有元とIDの組で選択するよう修正。予定日そのものとホームへの繰越を分けた。[旧U02の6箇所](legacy-red.log) も [修正後43件](legacy-green.log) で確認した。
2. **学習の根拠**　別々の原文から確かに受講したと2回採用した場合と単なる転記を区別。親を削除・未着手に直しても後の独立した履修を保持。[修正前](records-proof-unit-red.log)・[親の訂正](records-proof-state-red.log)・[修正後](records-proof-state-release.log)。
3. **acec0766**　案件設定からの反復化、委任への変更、空欄、休養中の完了、後続登録後の取消、同名改題が通る。[6箇所を再現](settings-red.log) し、保存境界に制約を追加。[関連34件](settings-green.log) が成功。
4. **28da5fe8**　標準の確認ダイアログが単体の対照試験を含めて停止。[旧ホスト記録](28da5fe8/history-view-20261227-094734-88851.log)。検査環境と製品固有の原因は区別できないため、その行に対象と復元方法を示す確認へ変更。
5. **cdb5fb28**　直前版との差分は学習画面1ファイル。表示、キャンセル、確定、削除済み一覧からの復元と編集保存を確認。[画像一覧](../Review.html)・[配布物検査](package.log)。

## 照合方法

Verifierが `shasum -a 256`、読み取り専用のPython、ソース追跡、試験ログ比較、画面の目視を実施。実行担当が作成した試験出力と独立した入力・結果照合を区別した。配布物の68メンバーはVerifierがアーカイブ内からバイト比較。統括側でも展開と改変検出を別に実施した。実機とループバック通信は [Dotの再検収表](../DOT.md) に引き継ぐ。
