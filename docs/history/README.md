# Scope の開発と品質検証

初期の「開発ポスト」から **v6.0 Build 36 の FOLD＋LIGHT** までを、当時の計画、試験、差し戻し、修正、導入の順に追えるようにした。対象は2026年12月27日までの記録。通常版の最終更新は同日16:29（日本時間）、Mac・iPhone ともに `cbdf8044`。

| 調べたいこと | 開く資料 |
| --- | --- |
| どの版で何が変わり、どこまで検収されたか | [試作から通常版30](early.md) · [Scope Lab から FOLD＋LIGHT](releases.md) |
| どんな操作で問題が起き、どう修正したか | [初期の課題と修正](early-issues.md) · [Lab 以降の課題と修正](issues.md) |
| どの環境で失敗・スキップし、再検査でどうなったか | [構成別のテスト結果](tests.md) · [221件のテスト名と公開ソース](test-cases.md) |
| 元の判断をどこで確認できるか | [証拠の索引](evidence.md) · [全体計画](../historical-reports/PLAN-Scope-20261226-1716.md) |
| 公開用のソースで何が確認されたか | [公開時の検査](../PUBLIC-EXPORT-TESTS.md) · [英語の要約](../VERIFICATION.md) |

## 検収結果が変わった例

- **Build 20 → 21**　内部の高さを測った試験では開閉成功。Mac のボタン操作で見出しの移動が一瞬で終わると判明し、修正後に録画で再確認した。[EP12](early-issues.md#保存同期と画面操作)
- **Build 34 → 35**　34 は両構成とも197件合格。ただし次の作業を登録すると進捗が 1/3 から 0/3 に戻り、導入を見送った。35 で当日完了を維持して翌日へ予約し、再ログイン後も確認した。[差し戻し](../historical-reports/Actions-20261227-0933/Dot-Acceptance-20261227-0954/RESULTS.md) · [再検収](../historical-reports/Progress-20261227-1002/Dot-Acceptance-20261227-1018/RESULTS.md)
- **Build 36 内の変更**　`4719ba63` は Mac の検査用ホストで合格後、通常版の完全終了後の起動でロゴが表示されなかった。Mac 限定の修正、端末別のアイコン更新を経て、FOLD＋LIGHT を両端末に反映した。[実環境での発見](../historical-reports/Launch-20261227-1428/Dot-Acceptance-20261227-1458/Mac-live-20261227-1510/RESULTS.md) · [候補と導入先](releases.md) · [最終候補の受領検収](../historical-reports/FOLD-20261227-1559/Dot-Acceptance-20261227-162034/DOT-QA.md)

## 現行版の判定

[最終候補](../historical-reports/FOLD-20261227-1559/Evidence/independent.md)の PostCore は **Debug 221合格・Release 221合格**。それぞれ失敗0・スキップ0。同名の221件に対する結果で、部分試験、再試行、状態27条件、時計142条件を加算しない。Mac の独立した GUI と iPhone Simulator では、完全終了後に起動を録画して確認した。公開用ソースの検査と通常版の導入結果は別に記録した。

### GitHub Issues の登録候補

現行版に残ることを記録と公開ソースの両方で確認した[保守課題](issues.md#現行版の保守課題)は次の2件。いずれもビルド時の警告で、公開登録はしていない。現行候補で再現が確認された未解決の製品不具合は見つからなかった。

| 候補 | 対象と完了条件 |
| --- | --- |
| M01　日報の受け入れ処理の戻り値をテストで検証する | [Scope22Tests の3箇所](../../Tests/PostCoreTests/Scope22Tests.swift#L11-L27)・[Scope24Tests の1箇所](../../Tests/PostCoreTests/Scope24Tests.swift#L26)。[返却値の意味](../../Sources/PostCore/PostStore.swift#L505)を踏まえ、期待値を検査し、両構成で未使用警告が解消すること |
| M02　SwiftUI の旧形式の onChange による警告を解消する | [アプリ](../../App/DevPostApp.swift#L238)・[学習画面](../../App/LearningPage.swift#L250)・[起動と画面更新](../../App/ScopeView.swift#L214)等。既存の対応 OS と初回・変更時の挙動を保ち、両 OS 向けビルドで確認すること |

## 現行版で未確認の範囲

- 通常版 Mac での認証入力以降、物理 iPhone での起動演出・スキップ・既存認証・保存・再起動。iPhone の導入直前直後の保全は確認済み。Simulator の認証・保存・復元は別の試験。
- Mac の物理キーと iPhone のフリックによる日本語変換中の編集・移動・保存、小画面、VoiceOver、OS 設定による動きの低減。初期の EP23 は検査用の候補送りで、現行アプリへの影響は確認不能。
- 現行版の実機間の QR 接続、双方向 Wi-Fi 同期、競合、再送後の差分。学習概要や担当・活動・予定の共有拡張は[将来の仕様](../historical-reports/Routines-20261226-2119/RESULTS.md)として記録されている。

過去の「未完」「保留」はその時点の判断。未検証、確認不能、将来の仕様を現行の不具合には数えていない。[検証の限界](issues.md#検証の限界) · [プロジェクトに戻る](../../README.md)
