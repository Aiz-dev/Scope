> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope 1.0 Build 35　日次進捗の再検収
2026年12月27日　隔離候補 `6cdda08c`

**日次進捗の修正は独立再検収に合格。総合判定は保留です。** 通常版Build 33、実データ、既存認証は変更していません。Dotへは再検収用として渡します。

[Dot向けの検査手順](DOT.md)　[ソース候補](Scope-1.0-35-6cdda08c-source.tar.gz)　[Macの操作画面41枚](Review.html)　[独立判定](Evidence/independent.md)　[差分](Evidence/build34-to-35.diff)　[実行計画](../PLAN-Scope-20261226-1716.md)

## 修正結果

旧版は後続を当日の未完として登録し、同じ段階の完了行を未完行で置き換えていました。[DotのiOS画面](../Actions-20261227-0933/Dot-Acceptance-20261227-0954/Screens/successor-same-day.png) で確認した0/3への戻りを、[修正前の失敗テスト](Evidence/daily-red.log) で再現しました。

既存の完了日・予定日・継続日を利用し、[学習作業の登録](Workspace/Sources/PostCore/StudyAction.swift) で完了後の後続だけを次の学習日に割り当てます。[日付計算](Workspace/Sources/PostCore/Today.swift) は週休と休養期間を飛ばします。[ホーム](Workspace/App/DevHome.swift) と [タスク一覧](Workspace/App/TaskBoard.swift) は同じ当日行を参照します。日次進捗の数字・バーをそろえ、追加学習は別枠にしました。授業や習熟度を自動で加算しません。

| 合成日付12月27日の操作 | 保存直後 | 次の作業 |
|---|---|---|
| 体系30分を完了し「書いて」を記録 | [1/3を維持](Screens/Daily/Mac-01-saved.png) | 01-ToDoの実践40分 |
| 実践の完了後に後続を記録 | [2/3を維持](Screens/Daily/Mac-02-saved.png) | 復習・記録20分 |
| 復習の完了後に後続を記録 | [3/3を維持](Screens/Daily/Mac-03-saved.png) | 他のタスクがなければ当日完了 |
| 合成日付12月28日に別プロセスで復元 | [予約した3件](Screens/Daily/Mac-next-after-03.png) | 「書いて」から開始 |

独立Verifierが初稿で見つけた、追加学習の完了行から別の予約を開ける問題も修正しました。[再操作](Evidence/daily-ui-board-check-20261227-101243-98200.log) で完了した追加行は編集を開かず、未完了の追加行は自身、完了した基本行は後続を開くことを確認しました。

## 検証の内訳

| 項目 | 結果と証拠 |
|---|---|
| 新規の[日次回帰](Workspace/Tests/PostCoreTests/DailyProgressTests.swift) | 両構成で11/11。完了後の新ID、未完の同一ID、重複防止、週休と1月4〜10日、指定休養、1月11日再開、旧形式の復元、追加学習・単発・Agenticを含む |
| [Debug全件](Evidence/verified/independent-debug-full.log)・[Release全件](Evidence/verified/independent-release-full.log) | 各208件中204合格、3失敗、1スキップ。既存197件は制作環境の旧候補とテスト名・結果がすべて一致。[Dotの旧版成績](Evidence/dot-baseline.log) は別環境のため合格に算入していない |
| [非LANの再実行](Evidence/verified/suite-status.log) | 両構成で202/202。メモリ内の補助試験は [Debug](Evidence/verified/supplement-debug.log)・[Release](Evidence/verified/supplement-release.log) 各4/4 |
| [Mac隔離SwiftUI](Evidence/daily-ui-6cdda08c-audit.log) | 1160、320、390pt幅。21回のホーム操作、12回の編集保存、6件の翌日復元と一覧操作。合成データのMacホストで、Returnで保存。非表示ウィンドウで撮影した編集シートでは標準ボタンの文字が写らない。iOSキーボードやIME変換は未検収 |
| [7プロセスの保存・再起動](Evidence/verified/restart.log) | Build 33形式の合成データで学習記録の編集・削除・復元、休養明けの継続、後続予約、報告原文の保持を確認。メモ・ログ・添付・認証の保護用ダミーと元のJSONは不変。実物のキーチェーンは使用していない |
| ビルド | [Mac Release](Evidence/verified/build-macosx.log)・[iPhone Debug](Evidence/verified/build-iphoneos.log) は未署名で成功。[Simulator Debug](Evidence/verified/build-iphonesimulator.log) はSimulator用署名を検査。3 SDKの入力は同一 |
| [専用Simulator版](Evidence/verified/isolated-build.log) | 別IDの `Scope 35 Check` を作成。プロジェクト設定のみ変更し、残り66件は同一。ZIP展開後の署名と全内容が一致。インストール・起動は未実施 |
| [原本と配布物](Evidence/verified/audit.log) | 通常版原本63/63、Build 34の66/66、候補67/67。6変更と新規試験1。旧試験26ファイル、正式ロゴ、モーション、認証、同期処理、ノート保存は同一。アーカイブの全69ファイルを照合し、改変した検査用コピーの拒否を確認 |

## Dotへ残す検査

- LANの失敗は日次同期の再試行・更新競合、メモの双方向コピー、計画・ピン・改名の3件で、例外は `CancellationError`。TCPの1件は待ち受け権限でスキップ。[127.0.0.1の待ち受け](Evidence/loopback.log) 自体も拒否された。Dotの許可環境で各208件が失敗・スキップなしになるまで保留。
- [simctlの再試行](Evidence/verified/simulator-retry.log) はCode 61。Computer UseでXcodeの利用は許可されず、Device Hubに表示されたのは旧候補。Build 35の実際のiOS画面で「書いて」の保存、1/3と実践優先、完全終了後の再ログイン、2/3と3/3を検証する。
- 開発用の正式署名、物理iPhone、端末間Wi-Fi、実機でのモーションも未確認。今回の依頼では通常版への反映は行わない。

最終候補のビルド・試験ログは [Evidence/verified](Evidence/verified/) に集約した。[初稿の証拠](Evidence/first-9a1c7e34/) と検査ホストの調整中ログは経緯の保存用で、判定には最終版の記録を使用した。
