> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope Lab　開発専用版の検収記録

2026年12月26日 JST　隔離候補 `e51adb73`　**総合判定は保留**

ホーム、タスク、学習、開発、メモ、報告取り込みを実装した。独立検収では差し戻した修正とデータ検査が合格した。実機操作と実通信の条件が残るため、通常版へ反映していない。通常版のソース、設定、認証、署名、実データ、Dev Path は変更していない。

[画面集 28点](Review.html)　[日時付きPLAN](PLAN-Scope-20261226-1716.md)　[仕様と設計判断](SPEC.md)　[検査集計](Evidence/summary.json)　[隔離版のソース](ScopeLab-e51adb73-source.tar.gz)

## 画面と操作

[Macのホーム](Screens/Mac.png)　[iPhone幅のホーム](Screens/iPhone-width.png)　[進捗と予定](Screens/iPhone-schedule.png)　[タスク](Screens/Tasks-Mac.png)　[学習](Screens/Learn-iPhone-width.png)　[開発](Screens/Case-Mac.png)　[報告](Screens/Report-Mac.png)　[メモ](Screens/MemoWriting.png)

架空データを使い、候補のSwiftUI画面をMac上でオフスクリーン描画した。Macは1440×900と820×700、縦長は390×844と320×640ポイント。縦長はiPhone向け幅の参考表示。iOSのフォント、キーボード、セーフエリア、指での操作は未確認。

### Phase 3 の独立検収

一次検収の差し戻し後、日課を単発に変更したときの履歴、日付をまたいだ操作、別案件の同じタスクID、改名、別ウインドウからの担当変更、下書きの消失に対処。未来日とAI委任を除き、ホームと案件詳細で本人の次の行動を揃えた。[再検収時の79件](Evidence/p3b-core.log)はLANSyncTestsを除いて全件合格。[当時の画面](Phase3-Screens/Mac.png)と[当時の操作記録](Evidence/p3b-ui.log)も保存した。

| 架空データでの操作 | 表示と保存内容 |
|---|---|
| [初期表示](Screens/Mac.png) → [始める](Screens/Start.png) | 2/5のまま。「変数と型の基礎」を表示 |
| [完了して次へ](Screens/Complete.png) | 3/5に増え、次に「01-ToDoの型定義」を表示 |
| [完了を取り消す](Screens/Undo.png) | 2/5に戻る。履歴件数も2→3→2。翌日は日課1件だけが未完了 |
| [本文だけでメモ保存](Screens/MemoWriting.png) → [ホーム](Screens/Returned.png) → [別プロセス](Screens/Reopened.png) | 「型検査についての気づき」を再読込。ホーム3枚の画像は同一 |

[最終操作記録](Evidence/render.log)ではSwiftUIボタンに渡した処理を直接呼び、Macの本文エディタに日本語を挿入した。マウスやタッチの到達判定、物理キーボードの変換は未検証。検証用プロセスを36491から36616に替え、報告・学習各1件、共通・案件別・日報の下書きを再読込した。

この環境では別プロセスにUserDefaultsが残らなかった。隔離版で計画・ツール設定の控えを `scope-dev-v1.json`、下書きの控えを `scope-drafts-v1` に保持する仕組みを追加。既存値を優先し、欠けた場合のみ復元する。最終試験は手動で状態を渡さずに合格。通常環境でのUserDefaultsの持続性は未確認。[修正前](Evidence/restart-old.log)　[修正後と削除後](Evidence/restart-new.log)　[回帰試験](Evidence/recovery-test.log)　[検索条件の抽出試験](Evidence/search.log)

## 追補の反映と後続工程

- **学習**　2026年12月27日〜2027年6月30日の10章、必修30・発展4、休養週と先取りを反映した。履修・理解度・自力実装・復習の4軸、本人の4能力の証拠、5つの学習状態を分けた。ヒントの有無と後日の定着も区別する。正式な単元IDと日付を推測で埋めず、Codex側の `progress.md` へ書き戻さない。
- **開発**　実践開発とAgentic Codingを分けて段階、完了条件、判断待ち、本人の次の作業を表示。改名後も過去ログを参照でき、同名で作り直した別案件には過去の関連を引き継がない。Observatoryはリンクで参照する。
- **報告**　端末内の日本語ルールで候補を抽出し、原文と並べて修正・除外できる。本人の確認後に原文と採用内容をまとめて保存。再編集で確認を解除する。自由記述のすべてを判定できる保証はなく、不明な箇所は本人の確認に残す。
- **指定例の実測**　追補の型検査の報告は「履修済み／ヒントあり／自力実装は未実施／復習予定」。01-ToDoを関連付け、Codexによるテスト合格3件の本人習熟への加算は0件。確認前と取消時は保存内容が不変。確認後に報告と学習の記録が各1件。重複・中断・曖昧な表現・追記による上書きも回帰試験に含めた。[入力](Screens/Report-Input.png)　[候補](Screens/Report-Mac.png)　[確認](Screens/Report-Checked.png)　[登録後](Screens/Learn-Mac.png)
- **保存互換**　架空の旧版データをBuild 30→候補→Build 30→候補と読み書き。旧メモ、日付未記録、非開発の記録、改名、完了履歴と候補固有の期限・学習・報告を確認。バックアップの展開後も再読込に成功。1,200件の検証は保存・集計処理の試験で、実機のスクロール性能は未測定。[往復と復元](Evidence/bridge-final.log)

## ビルドと試験結果

Xcode 27.3、arm64、Debug構成の署名なしビルドは[macOS](Evidence/final-macosx.log)、[iOS Simulator](Evidence/final-iphonesimulator.log)、[iOS実機向け](Evidence/final-iphoneos.log)で成功。インストール、署名、実機起動は未実施。

| Swiftテスト | 実行対象 | 合格 | 失敗 | スキップ |
|---|---:|---:|---:|---:|
| [改修前 Debug](Evidence/baseline-debug.log) | 44 | 40 | 3 | 1 |
| [改修前 Release](Evidence/base-release-xctest.log) | 44 | 40 | 3 | 1 |
| [最終候補 Debug](Evidence/final-debug.log) | 115 | 111 | 3 | 1 |
| [最終候補 Release](Evidence/final-release.log) | 115 | 111 | 3 | 1 |

改修前のReleaseはdsymutilのエラー後、生成済みのテストをxctestで直接実行した。各構成とも元の44件の結果がテスト名ごとに一致し、追加71件は全件合格。全件試験の判定は両構成とも**不合格**のまま。

- 3件の失敗はLANSyncTestsの `testDaySyncRetryUpdateAndConflict`、`testManualMemoSyncCopiesBothDirectionsOnceAndKeepsOtherDataLocal`、`testPlansPinsRenameConflictAndLaunch`。いずれも `CancellationError()`。残る `testTCPOnLoopback` はループバック待受の権限不足でスキップ。3件の原因は実通信可能な環境で切り分ける。
- 補足検査では一時コピーだけの[通信部分を置換](Evidence/MemorySync-transport.diff)した。改修前・候補とも[Debug](Evidence/c-sync-debug.log)と[Release](Evidence/c-sync-release.log)で各3件合格。競合時の両方保持、再送・再同期差分ゼロをメモリ上で確認。実際の端末間の合格数には算入しない。
- [CoreSimulatorService接続](Evidence/simulator.log)は接続拒否（コード61）。iOSの実行は未確認。実機のDynamic Type、VoiceOver、Reduce MotionはMac描画から判定できない。

## 保存場所と保護の確認

- [隔離プロジェクト](Workspace/DevPost.xcodeproj)はスキーム `DevPost`、生成物 `ScopeLab`。通常版と異なる `local.devpost.notebook.sandbox20261226`、保存先 `Scope-Lab-20261226` を使用。UserDefaultsとKeychainのサービス名も分離した。外部接続をコードで停止し、通常版から自動取込しない。[生成物とコードの照合](Evidence/isolated-final.txt)
- 調査対象の[原本31ファイル](Evidence/source-final.txt)と[要件・画面資料6点](Evidence/refs-final.txt)は作業前のSHA-256とすべて一致。[コピーの差分](Evidence/changes.txt)は既存6ファイルの変更と22ファイルの追加。元のテスト本文と通信実装は維持した。コピーのREADMEとScriptsはBuild 30時点の資料。
- [候補の照合一覧](Evidence/final.sha256)自体のSHA-256は `e51adb738dad1ef35ee96eaccc82bd0942d3de8ad8bed02c61194875a694a09d`。独立担当は検収前後で対象51ファイルを照合した。短縮名はこの値の先頭8文字。ソースのアーカイブにはWorkspaceとSPEC.mdが入り、展開後の全体比較で差分ゼロ。[復元照合](Evidence/candidate-restored.txt)　[両アーカイブの検査値](Evidence/packages.sha256)
- `Build30-source.tar.gz` は改修前の開発ファイルの控え。通常版の実データのバックアップは行っていない。検査用スクリプトと証跡はこのフォルダのValidation・Evidenceに分けて保存した。

## 残る検収と通常版への反映条件

1. **画面と入力**　[再確認時](Evidence/simulator-recheck.log)にもSimulatorに接続できなかった。利用可能になったら隔離版でiPhoneの標準幅・小画面を実行し、v3の文字、余白、色、数値、下部タブ、進捗から予定までのスクロールを比較する。Macでクリックとキーボード、iPhoneでフリックと候補選択、両方で挿入・未確定文字・保存・画面移動・下書き復帰・再起動を実測する。アクセシビリティの設定別に読み上げ順、操作範囲、文字切れも確認する。
2. **通信**　ループバックを許可された環境で改修前と候補の全件試験を再実行。今回の隔離候補は通信停止のまま保管する。実機向け署名と検証端末間の接続範囲が決まったら、別の隔離した検証用ビルドだけで架空データを使う。QR接続、Mac→iPhone→Mac、再送、競合、再同期差分ゼロ、端末限定項目の非転送を確認。通常版を接続相手にしない。
3. **再検収**　各失敗の再現手順と修正、差分、端末・OS、操作前後の画面、再読込結果を記録し、独立担当が再判定する。実機画面とv3で未確定だった詳細画面を本人確認に回す。失敗や未測定の必須項目があれば保留を続ける。
4. **通常版に関する案・未実施**　反映・移行範囲について本人の最終承認を得るまで通常版に触れない。承認後に現行のソースとビルド、データと添付、設定、同期状態を保護し、復元可能性を隔離コピーで確認してから反映する。署名と認証領域の連続性を確認し、秘密情報は書き出さない。異常時は同期を止め、新規記録を保全してから、旧版と退避済みの対応データに戻す。起動・認証・件数・履歴・下書き・同期を再検収する。

## 検査の再現

このフォルダで実行する。最初の2行は既存記録の照合。残りは一時ディレクトリを作成し、架空データで再試験する。Xcodeはこの検証に用いた場所をプロセス内で指定する。通常版の起動・インストール・設定変更の手順は含めていない。

```sh
python3 Validation/audit.py
shasum -a 256 -c Evidence/packages.sha256

export DEVELOPER_DIR="$HOME/Downloads/Xcode.app/Contents/Developer"
export T="$(mktemp -d [temporary path omitted])"
export E="$T/Results" SCREENS="$T/Screens"
bash Validation/verify.sh builds
bash Validation/run.sh
bash Validation/search.sh
bash Validation/bridge.sh
python3 Validation/MemorySync.py
python3 Validation/MemorySync.py --release
bash Validation/verify.sh tests
```

最後の全件試験で失敗がある場合は終了値が0以外になる。新しい結果は一時ディレクトリ内で確認し、今回の証跡と混ぜない。検査集計は、保存済みの試験結果、ソースと参考資料、画像の一致、ビルド結果を照合する。端末の操作を再現する機能は含まない。
