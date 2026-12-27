> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Dot独立検収｜Scope 1.0 Build 34 cdb5fb28

2026-12-27 09:54〜10:00 JST

**総合判定：差し戻し（実装・自動試験・正式署名は合格、学習の順序と日次進捗に仕様不一致を実操作で確認）。通常版への導入は未実施。**

| 項目 | 結果 |
|---|---|
| 配布アーカイブ SHA-256と66ファイルの照合 | 合格 cdb5fb28 |
| Debug/Release全件 | 各197/197、計394/394。スキップ0。LAN各6、管理同期各8、行動各14、学習履歴各15 |
| Mac Release・iPhone Debugの署名、同一Team/Bundle ID、1.0(34) | 合格。iOSプロファイルは12/31 18:22 JST期限、接続iPhoneに適合 |
| 旧版からの合成データ、7過程再起動・保護ファイル | 合格。Logs/restart.log |
| Mac隔離SwiftUI実操作 | 3幅のホーム開始/完了/取消、学習履歴の編集/取消/削除/復元が再試験合格。Mac-UI-logs、Mac-UI-screens参照。実Macの現用アプリの操作ではない |
| iOS専用Simulatorの初期認証、完全終了、再ログイン | 合格。検査用Bundle ID local.devpost.notebook.sandbox20261227、テスト専用一時値のみ使用（秘密値は記録していない） |
| iOSホーム表示・開始・完了・取消 | 合格、3段階、90分、0/3→1/3→0/3 |
| iOS日本語の実キーボード入力、変換、保存・再起動 | 合格。体系学習の行を編集して元IDを維持、再ログイン後も保持 |
| iOS後続作業の登録 | 新IDを付与する処理自体は合格。ただし以下の仕様不一致 |
| 物理iPhone操作、実際のMac↔iPhone Wi-Fi、実機モーション体感 | 未確認。現用端末にはインストールしていない |
| 通常版の原本保護 | 63/63ハッシュ一致、通常版アプリ・実データ・認証・設定に書き込みなし |

## 差し戻し：後続作業登録による日次進捗の巻き戻り

実際のiOS操作で確認。
1. 12/27のホームは体系30分、実践40分、復習20分、計90分、0/3。
2. 体系学習を完了。1/3に進み「次の作業」が01-ToDoになる。
3. 完了した体系学習の「次の作業を記録」から合成入力（日本語変換で「書いて」を入力）し保存。
4. 新IDで作業が作成されるが、今日の進捗が0/3に戻り、ホームの「次の作業」は新しい体系学習へ巻き戻る。Screens/successor-same-day.png。
5. StudyAction.swift の setWork は新規作業を max(day, LearningPlan.start) で当日から有効化する。Today.next は表示順で未完了先頭を選択する。日単位の学習ステージ達成と次の具体的行動のキューが分離されていない。

本人が確定した30→40→20分の実践順、完了した段階の維持、翌日への引き継ぎを同時に成り立たせるには、当日完了したステージの後続は既定で次の学習日から表示し、当日の完了と次ステージを保持すべき。明示的な当日追加は別扱いにする。既存の中断同一ID、完了後新ID、休養、単発・Agenticの動作、旧日課/データ保護、習得判定の分離を維持する。

## 注意
正規ビルドの署名済みアプリはSigned内に保管するが、この候補は本番に導入しない。Simulatorは別IDで隔離し、現用iPhoneへの導入をしていない。通信自動試験の合格と物理端末間通信の合格は区別する。通常版の63ファイルは前後同一。
