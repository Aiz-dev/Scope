> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope Lab　モーションと再検収

2026年12月26日 JST　候補 `2652b49d`　**実機と通信を含む総合検収は保留**

[操作の比較画面](Review.html)　[日時付きPLAN](../PLAN-Scope-20261226-1716.md)　[本人決定と設計](MOTION.md)　[独立検収](Evidence/independent.md)　[検査集計](Evidence/summary.json)　[ソース](ScopeLab-2652b49d-source.tar.gz)

## 検収で分かったこと

タスクの完了と取消、次の行動、進捗数字とバー、各タブ、案件の段階、学習履歴、メモ、報告の候補・確認・結果に反応を付けた。既存の紺・淡い青・等幅数字と操作の順序を保持。押下は0.13秒、行は0.20秒、画面は0.24秒、進捗は0.26秒に設定した。保存や取消はアニメーション終了を待たない。シートの開閉はOS標準を保ち、成功時は閉じた後に元の画面のヘッダーで結果を伝える。

| 試験 | 観察結果 | 証拠 |
|---|---|---|
| 完了・取り消し | 2/5→開始2/5→3/5で次は01-ToDo→取消2/5。翌日は日課1件のみ未完了 | [開始](Screens/Start.png)　[完了](Screens/Complete.png)　[取消](Screens/Undo.png) |
| 進捗バー | 完了時153→161→215→227→229px。取消時229→225→167→155→153px。中間値は取得した時点の幅 | [画面全体の計測](Evidence/frames-all.log)　[部品の連続計測](Evidence/cadence.log) |
| Reduce Motion | テスト用に読み取る環境値を切り替えた。完了・取消・学習への移動の各10コマすべてが確定後の画像と一致。OS設定は変更していない | [条件を固定する処理](Validation/reduced.sh)　[測定](Evidence/reduced.log) |
| 日本語メモ | TextKitの本文の途中に未確定文字を挿入、閉じて復元。「けんさ」を「検査」に置換し保存を連続2回呼んで記録1件。別プロセスで再読込 | [変換中](Screens/MarkedClose.png)　[保存](Screens/MemoSaved.png)　[再読込](Screens/Reopened.png) |
| 報告 | 未確認と取消で保存ゼロ。確認後2回の呼び出しでも報告・学習が各1件。AIのテスト合格は本人の実装に加算せず | [候補](Screens/Report-Mac.png)　[確認](Screens/Report-Checked.png)　[登録](Screens/ReportSaved.png) |
| 保存失敗から再試行 | 容量不足を返した場合に旧ダイアログの画面外試験が2回停止。登録欄に理由と再試行を表示するよう直した。原文・選択4/5・確認を保ち、再試行後の保存は各1件。独立再検収で合格 | [940pt](Failures/AfterError.png)　[390pt](Failures/ErrorNarrow.png)　[再試行試験](Evidence/failure.log) |

Mac上の検査はNSHostingViewでSwiftUIを画面外に描き、実際のボタン処理とTextKitのAPIをテストから呼んだ。低減条件はテスト専用の一時コピーで再現。時刻は記録ごとの経過時間で、ディスプレイのフレームレートは未測定。比較画面は撮影済みのコマを低速で再生し、操作前後と低減条件を選べる。[切替・停止のロジック](Evidence/review-js.log)と埋込画像を検査した。実ブラウザでの表示と端末での体感は未検収。

## 残り21項目の再判定

この表は前回の21項目を対象とする。今回の追加実装と差し戻しは同一PLAN末尾のM項目で別に追跡する。指定した端末、入力方法、本人の確認まで満たした項目だけを完了とする。

| ID | 今回の判定 | 確認結果、残る条件と根拠 |
|---|---|---|
| 0.9 | 不合格 | 改修前Debugは44件中40成功、3失敗、1スキップ。[再実行](Evidence/baseline-debug.log) |
| 0.10 | 不合格 | 改修前Releaseも同じ内訳。今回はSwiftPMで実行できた。[再実行](Evidence/baseline-release.log) |
| 1.12 | 本人確認待ち | 共有範囲は決定済み。未確定だった詳細画面・操作の採否は別。 [比較画面](Review.html) |
| 3.23 | 部分合格 | 進捗、翌日、メモの復帰・再読込は合格。実際の端末入力とiOS上の表示が残る。[処理記録](Evidence/render.log)　[独立判定](Evidence/independent.md) |
| 7.6 | 未測定 | Labの通信は停止。Mac→iPhoneの実転送は未実施。[接続制御](Workspace/App/LabEnvironment.swift) |
| 7.7 | 未測定 | iPhone→Macも未実施。実機一覧を取得できない。[照会](Evidence/device-access.log) |
| 7.8 | 未測定 | 再同期差分ゼロは前回のメモリ試験のみ。実際の往復後に再測定が必要。[今回の待受](Evidence/lan-trace.log)　[前回の補足](../Evidence/c-sync-debug.log) |
| 8.0a | 不合格 | Debug・Releaseとも115件中111成功、3失敗、1スキップ。旧44件の結果が一致、追加71件は各全件成功。[Debug](Evidence/final-debug.log)　[Release](Evidence/final-release.log) |
| 8.0b | 部分合格 | 3つの署名なしビルド成功。実端末・SimulatorのUI操作は未達。[Mac](Evidence/final-macosx.log)　[Simulator](Evidence/final-iphonesimulator.log)　[iOS](Evidence/final-iphoneos.log) |
| 8.2 | 未測定 | iOS上の標準・小画面は未確認。Mac参考表示のみ。[390pt](Screens/iPhone-width.png)　[320pt](Screens/Compact.png)　[接続結果](Evidence/targets.log) |
| 8.3 | 部分合格 | Mac描画でv3の2列、行動の順序、進捗の比率を照合。実機の書体、余白、セーフエリアを含む比較が残る。[Mac](Screens/Mac.png)　[v3](../../Scope-Dev-Mac-v3.png) |
| 8.5 | 部分合格 | 低減用テストで中間移動ゼロ。OS設定、Dynamic Type、VoiceOverは未確認。[通常・低減比較](Evidence/frames-all.log) |
| 8.6 | 未測定 | Mac物理キーとマウスの操作は未確認。アプリ操作の利用承認なし。[照会結果](Evidence/access-review.md) |
| 8.7 | 未測定 | iPhone実機でのフリック、変換候補、挿入は未確認。[端末一覧](Evidence/device-access.log) |
| 8.8 | 部分合格 | Mac TextKitで変換中の保存・閉じる・復帰に成功。実際の日本語入力機器とiPhone、移動中の確定は未確認。[変換試験](Evidence/render.log)　[低減時](Evidence/reduced.log) |
| 8.9 | 未測定 | QR接続から手動Wi-Fiまでの実機試験は未達。LAN待受でEPERM。[受信の診断](Evidence/lan-trace.log) |
| 9.4 | 部分提出 | Mac画面外描画とiPhone幅、試験結果を提出。実際のiOS画面は未取得。[画面集](Review.html) |
| 9.5 | 保留 | 前回ソースと隔離候補の復元を照合。通常版の実データのバックアップ・復元は未実施。移行可否は未確定。[前回版](Evidence/previous-verified.txt)　[候補](Evidence/archive-check.txt) |
| 9.6 | 最終承認前 | 本人の回答は将来の同期項目の決定。通常版の反映・実データ移行の承認は未取得。[決定](MOTION.md) |
| 9.7 | 反映していない | 調査対象の原本31件は開始時と終了時で一致。[開始](Evidence/source-start.txt)　[終了](Evidence/source-end.txt) |
| 9.8 | 反映前 | 通常版の起動・認証・データ保持の再検収は反映後に行う。現在は隔離のみ。[設定照合](Evidence/isolated.txt) |

### 通信の切り分け

[既存LANのみのDebug](Evidence/lan-debug.log)と[Release](Evidence/lan-release.log)でも各6件中2件成功。日報・メモ・計画の3件が `CancellationError()` で失敗し、TCPが1件スキップ。一時コピーの試験だけに[診断出力を追加](Evidence/lan-trace.diff)すると、4件すべてで受信待受の時点で `Operation not permitted` が発生した。[出力](Evidence/lan-trace.log)を参照。LANの処理本体、既存試験の判定と通常版は変更していない。端末間のデータ交換は未検収。

18:44に制作側で[端末一覧を再照会](Evidence/targets-final.log)。CoreSimulatorService、CoreDeviceServiceの両方に接続できなかった。Dot側での一覧取得成功は本人からの報告として記録した。画面操作ツールでもXcode、Device Hub、Scope Labの利用が承認されなかった。[操作環境の記録](Evidence/access-review.md)。端末の接続有無は判断できない。

### 共有範囲と移行判断

本人の選択により、今後の手動共有は確認済みの学習概要とタスクの担当・活動・予定が対象。報告原文、原文由来の自由記述、下書き、復元用の設定は端末内に残す。今回の候補に共有範囲の変更はない。提案を本人が既存の計画へ登録すると、そのタスク名は従来の共有対象になる。

**通常版への移行判断は保留。** 許可された環境で既存LAN試験、実iOS画面、実機の入力・アクセシビリティ、両方向の実機同期と再同期を再検収する必要がある。変更後の共有範囲の動作と非共有項目の保護も別途確認する。問題解消と独立合格の後に安全な移行案を提示する。実行には本人の最終承認を要する。
