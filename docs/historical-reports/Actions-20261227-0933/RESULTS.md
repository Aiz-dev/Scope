> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope 1.0 Build 34　次の作業と学習履歴

2026-12-27 09:52 JST　候補 `cdb5fb28`　起点は通常版 1.0 Build 33 `6914d63e`

**Dotでの追加検収に提出できる状態です。通常版への導入は保留です。** 通常版のコード63件は着手前と完了時に一致。現用のアプリ、保存データ、設定と認証を変更していません。データを扱う試験では架空の記録だけを使いました。

[Dotの検査・移行・復元手順](DOT.md)　[画面45枚の一覧](Review.html)　[独立判定](Evidence/independent.md)　[配布ソース](Scope-1.0-34-cdb5fb28-source.tar.gz)　[配布SHA-256](package.sha256)　[差分](Evidence/build33-to-34.diff)　[実行計画](../PLAN-Scope-20261226-1716.md)

## 使い方と変更点

- **今日のToDo**　体系学習、01-ToDo実践、復習・記録の順に作業を表示。30・40・20分は時間の目安です。最初はU01前半の教材・講義・演習、Node・npm・TSの環境構築の続き、理解度確認とprogress.mdの更新を示します。progress.mdの更新は本人の作業として表示し、外部の学習ファイルには書き込みません。
- **続きを残す**　作業名を押して本人の指示またはCodexの短い引き継ぎ文を登録します。未完了の間は同じIDで繰り越し、日付が変わっても複製しません。完了後は「次の作業を記録」から新しい行動を入れます。登録がなければ自動作成しません。明示的に追加した別の作業は残ります。
- **休養と単発**　通常週は週6日、初期の休養曜日は土曜、2027年1月4〜10日は休止。旧設定を優先します。単発タスクと本人が行うAgentic Codingの作業は休みでも表示し、委任した作業は本人の進捗から外します。案件の予定日は維持し、ホームで未完了を追えます。
- **学習記録**　「学習 → 学習の記録」で最新・以前の各記録を編集できます。「削除」を押すと、対象の下に確認と復元方法が表示されます。「この記録を削除」で集計から外れ、「削除した記録 → 復元」で元のIDと順番に戻ります。履修、理解、自力実装、復習と習熟状態を根拠から再計算します。タスク完了だけで習得にはなりません。
- **引き継ぎ**　Build 33の日課と達成履歴を保持し、以前に「今日」へ移した単元は所有元とIDを引き継ぎます。既存ロゴ、色、モーション共通部品、認証、メモ・ログ保存、通信処理を維持しました。新しい段階・繰越情報と学習履歴は端末内です。手動同期の範囲は拡張していません。初期化は不要です。

## 画面

| 条件 | Mac 1160pt | 320pt | 390pt |
|---|---|---|---|
| 初日 | [ホーム](Screens/Mac-first.png) | [ホーム](Screens/iPhone-320-first.png) | [ホーム](Screens/iPhone-390-first.png) |
| 繰越・未設定・動きの低減 | [翌日](Screens/Mac-reduced.png) | [翌日](Screens/iPhone-320-reduced.png) | [翌日](Screens/iPhone-390-reduced.png) |
| 休養と単発 | [休養](Screens/Mac-rest.png) | [休養](Screens/iPhone-320-rest.png) | [休養](Screens/iPhone-390-rest.png) |
| 学習履歴の削除確認 | [確認](Screens/History/Mac-confirm.png) | [確認](Screens/History/Width320-confirm.png) | [確認](Screens/History/Width390-confirm.png) |
| 復元後 | [復元](Screens/History/Mac-restored.png) | [復元](Screens/History/Width320-restored.png) | [復元](Screens/History/Width390-restored.png) |

すべてmacOSで候補のSwiftUIを隔離して描画した画面です。320/390ptはiPhone相当の幅で、iOSのスクリーンショットは未取得。ホーム単体の画像には通常版のウィンドウ枠やサイドバーを含みません。正式ロゴは資産と表示元ファイルの一致を確認しました。

## 検収結果

| 試験 | 実測 | 証跡 |
|---|---|---|
| 既存168件と追加29件の全件実行 | Debug・Release各197件。各193合格、LAN3失敗、1スキップ | [Debug](Evidence/independent-debug-full.log)・[Release](Evidence/independent-release-full.log) |
| LANSyncTests 6件を除いた再実行 | 各191/191合格。追加の行動14件・学習履歴15件をすべて含む | [Debug](Evidence/independent-debug-nonlan.log)・[Release](Evidence/independent-release-nonlan.log) |
| 通信の補助試験 | 元の検証行103行を保ったメモリ内経路で各4/4合格。TCPの合格には算入せず | [Debug](Evidence/supplement-debug.log)・[Release](Evidence/supplement-release.log) |
| SDKビルド | 1.0（34）。Mac ReleaseとiPhone Debugは未署名、Simulator Debugは署名確認 | [Mac](Evidence/build-macosx.log)・[iOS](Evidence/build-iphoneos.log)・[Simulator](Evidence/build-iphonesimulator.log) |
| 旧版からの保存互換 | Build 33で合成記録を作成し、34で読み込み・中断・訂正・休養・削除・復元・完了・次の行動を確認。合計7プロセス。元の報告と保護用の架空ファイルが一致 | [再起動ログ](Evidence/restart.log) |
| ホームの実操作 | 3幅で7操作ずつ。開始、完了、次の作業入力の呼び出し、取消、2段階の編集対象と単発追加。0/4→1/4→0/4。320ptでReduce Motion有効 | [マウス操作](Evidence/interaction-20261227-094732-88342.log)・[描画](Evidence/preview-20261227-094713-88347.log) |
| 学習ページの実操作 | 3幅で削除要求・キャンセル・再要求・確定・復元。集計1→0→1。Mac編集シートで入力後Return保存、同じIDと原文を保持 | [マウス・入力](Evidence/history-view-20261227-094927-90130.log)・[保存後](Screens/History/Mac-saved.png) |
| 通常版の保全と梱包 | 指示と画像2枚、全34単元、既存試験名と入力、変更14ファイル、画面45枚、原本63件、展開68件を照合し、意図的に改変した検査用の複製を拒否 | [監査](Evidence/audit.log)・[着手前](Evidence/original-before.log)・[完了時](Evidence/original-after.log)・[展開確認](Evidence/package.log) |

## 未確認と導入条件

- [待受が拒否](Evidence/loopback.log) され、双方向メモ、日報、案件の3試験はCancellationError、ループバック1件はスキップ。同じ環境のBuild 33と同じ4件です。前版のDot側の合格は今回の判定に使用していません。
- [CoreSimulatorServiceに接続できず](Evidence/simulator-list.log)、iOS起動・タッチ・日本語IMEは未確認。署名済みのMacと実iPhoneでの認証、保存・完全終了・再起動、手動Wi-Fi同期、アニメーションと動きの低減の体感は残っています。アプリ全体を現用環境で起動していません。
- 編集シートの撮影画像は標準ボタンの文字が写っていません。Return操作で保存できましたが、ボタンの実機での可読性とクリック保存は要確認です。ホーム操作は隔離した親画面と実モデル、学習の操作はメモリ、ディスク保存は別プロセスで確認しています。
- [独立Verifierの7項目](Evidence/independent.md) は5項目合格、2項目保留。Dotの許可環境での確認と、今回の本人承認が済んでから移行できます。復元時はBuild 33のアプリと同時点のデータ・設定を組にして戻します。
