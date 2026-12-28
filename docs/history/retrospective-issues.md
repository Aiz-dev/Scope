# Issue遡及登録台帳

2026-12-28に、以前の検収記録をGitHub Issueとして整理した。過去に実在しなかったIssue・PRやコミットを当時のものとして作っていない。初期〜Build 36の86台帳行は同一原因または同じ検証工程の単位に統合。解決範囲は各Issue本文の再現条件・証拠に限定する。

| GitHub Issue | 元台帳ID | 登録時の状態 |
|---|---|---|
| [#4 ［バグ修正］ログ・メモの下書きの消失、混在、競合を防止](https://github.com/Aiz-dev/Scope/issues/4) | EP08, EP13, EP14, EP15, 30-09, 30-10, 30-12 | 解決済み |
| [#5 ［バグ修正］日本語変換・途中挿入で文字が欠ける／カーソルが移動する](https://github.com/Aiz-dev/Scope/issues/5) | EP19, EP20, EP21, EP22 | 解決済み |
| [#6 ［バグ修正］日課・単発タスクの完了履歴と日付境界を保持](https://github.com/Aiz-dev/Scope/issues/6) | EP16, 30-05, 30-06, 30-08, 30-11, 33-01, 34-01, 34-05 | 解決済み |
| [#7 ［バグ修正］案件間のタスクID衝突・次の作業の重複を防止](https://github.com/Aiz-dev/Scope/issues/7) | 30-07, 33-09, 34-03, 34-06, 34-08 | 解決済み |
| [#8 ［バグ修正］学習実績・AI支援・本人の自力実装の誤判定を防止](https://github.com/Aiz-dev/Scope/issues/8) | 30-13, 30-14, 30-15, 30-16, 30-17, 33-03, 33-08, 34-02, 34-07 | 解決済み |
| [#9 ［バグ修正］削除した案件・別名の復活と管理データの復元競合を防止](https://github.com/Aiz-dev/Scope/issues/9) | 33-02, 33-05, 33-06, 33-07 | 解決済み |
| [#10 ［バグ修正］管理初期化後の旧クライアントからの計画同期を拒否](https://github.com/Aiz-dev/Scope/issues/10) | 33-04, 33-10 | 解決済み |
| [#11 ［バグ修正］後続作業の登録で今日の進捗が巻き戻る／別予約を誤編集する](https://github.com/Aiz-dev/Scope/issues/11) | 34-11, 35-01, 35-02 | 解決済み |
| [#12 ［バグ修正］体系学習ToDo欠落・学習記録削除後のU01復旧](https://github.com/Aiz-dev/Scope/issues/12) | 36-01, 36-02, 36-03, 36-04, 36-05, 36-06 | 解決済み |
| [#13 ［バグ修正］ログ・メモ開閉と操作時モーションの表示品質](https://github.com/Aiz-dev/Scope/issues/13) | EP12, 30-18 | 解決済み |
| [#14 ［バグ修正］報告の保存失敗・学習履歴の削除確認で操作が停止する](https://github.com/Aiz-dev/Scope/issues/14) | 30-19, 34-09 | 解決済み |
| [#15 ［バグ修正］認証ストアエラー・初回設定への誤転用を防止](https://github.com/Aiz-dev/Scope/issues/15) | 30-20, 30-21 | 解決済み |
| [#16 ［バグ修正］タブ・完了一覧のアクセシビリティ選択属性が誤る](https://github.com/Aiz-dev/Scope/issues/16) | 30-25 | 解決済み |
| [#17 ［バグ修正］起動演出の途中切れ・完成形飛び・白画面を修正](https://github.com/Aiz-dev/Scope/issues/17) | 36-07, 36-09, 36-10, 36-11, 36-12, 36-15, 36-16 | 解決済み |
| [#18 ［バグ修正］Macで完全終了後の起動アニメーションが再生されない](https://github.com/Aiz-dev/Scope/issues/18) | 36-14 | 解決済み |
| [#19 ［検証］初期・LabのSwiftPM／TCP／ビルド検査の制限と再試験](https://github.com/Aiz-dev/Scope/issues/19) | EP01, EP03, 30-01, 30-02, 30-03, 30-12a, 34-04, V01 | 解決済み |
| [#20 ［検証］描画・操作・録画・認証の検査手順の差し戻しと再試験](https://github.com/Aiz-dev/Scope/issues/20) | EP10, EP11, EP17, 35-03, 36-08, 36-13, 36-17, 36-18, V02 | 解決済み |
| [#21 ［検証］署名・統合・バックアップ・導入時の保全停止と再確認](https://github.com/Aiz-dev/Scope/issues/21) | EP24, 31-01, 31-02, 31-03, 31-04, 33-11 | 解決済み |
| [#22 ［バグ修正］学習記録・次のToDoがWi-Fi同期されない（Build 37）](https://github.com/Aiz-dev/Scope/issues/22) | 37-01 | 解決済み |
| [#23 ［バグ修正］学習履歴の開閉領域・Macの小さい文字・青い枠（Build 37）](https://github.com/Aiz-dev/Scope/issues/23) | 37-02, 37-03 | 解決済み |
| [#24 ［バグ修正］開発ログの入力・戻る操作・Markdown原文の保持（Build 38）](https://github.com/Aiz-dev/Scope/issues/24) | 38-01 | 解決済み |
| [#25 ［バグ修正］iPhoneの長文ログ閲覧でスクロールが破綻・表が見切れる（Build 39）](https://github.com/Aiz-dev/Scope/issues/25) | 39-01 | 要確認 |

既存の保守Issue [#1](https://github.com/Aiz-dev/Scope/issues/1)・[#2](https://github.com/Aiz-dev/Scope/issues/2)、キーボード不具合 [#3](https://github.com/Aiz-dev/Scope/issues/3) は未解決。初期とBuild 30〜36の別記録は [early-issues.md](early-issues.md)・[issues.md](issues.md) を参照。検査環境での停止や検査手順の不備は製品バグの数に含めない。
