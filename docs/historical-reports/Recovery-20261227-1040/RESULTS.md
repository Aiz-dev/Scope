> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope 1.0 Build 36　隔離版の検収結果

2026年12月27日　**99e5ac09**　学習の2件・AppIcon・起動演出は個別合格。**導入は保留**。通常版は1.0 Build 35のまま。原本67件は[作業前](Evidence/original-before.log)と[作業後](Evidence/launch/original-after.log)で一致。実データは閲覧・複製せず、実アプリの起動、設定やキーチェーンの変更、実機へのインストールを行っていない。

[起動記録を1回再生](Launch.png)　[画面とアイコンの比較](Review.html)　[独立Verifierの判定](Evidence/independent.md)　[Dotの検査手順と候補](DOT.md)　[変更差分](Evidence/build35-to-36.diff)

## 変えたところ

**1　体系学習が欠けて0/2になった問題**
未確認を表す `nil` が「未履修以外」に入り、最初の移行が終わると補う機会もなかった。[StudyAction.swift](Workspace/Sources/PostCore/StudyAction.swift)と[Learning.swift](Workspace/Sources/PostCore/Learning.swift)で、履修や実証、次の作業と記録の有無を別々に見る。初期状態はU01→実践→復習で0/3になる。学習済みや習得済みにはしない。

移行済みで自動復旧するのは、旧版が作った未編集の実践・復習の2件と未確認U01の1件があり、既存の学習行動や削除などの意図と競合しない場合だけ。削除済み学習記録はそのまま維持する。`firstLessonChecked` で初回判定を記録し、一般的な欠落補完をしない。既存の3段階の仕組みと、古い画面からの上書きを防ぐ保存処理を使う。表示順のみ[タスク一覧](Workspace/App/TaskBoard.swift)でも揃えた。[修正前](Screens/Recovery/red-Mac-history-home.png) ／ [修正後](Screens/Recovery/check-Mac-history-home.png) ／ [移行済みの翌日](Screens/Recovery/check-Mac-recovered-home.png)

**2　削除後にU01と教材・入力への案内が消えた問題**
旧画面はソフト削除した行も入る配列の空判定と開始日の一致を使っていた。[学習画面](Workspace/App/LearningPage.swift)で有効な履歴と予定、休養日、当日のタスクを参照する。未確認の記録を消してもU01「誰が型を調べ、誰が実行するか」、教材と記録ボタンが戻る。登録済みは同じ作業を開き、未登録は本人が1件追加できる。U02以降の進行と、同一単元の先行成果を新規の空欄記録で取り消さない。[削除後](Screens/Recovery/check-Mac-history-deleted.png) ／ [復元後](Screens/Recovery/check-Mac-history-restored.png) ／ [手動追加](Screens/Recovery/check-Mac-manual-before.png)

**3　正式なAppIcon**
正式な /Λ の既存描画コードが旧8ファイルを完全に再現することを[照合](Evidence/icon-source.log)してから、[塗りの1行](Evidence/renderer.diff)だけを #EDF1F7 から **#B6C9E9** に変更。Macの16・32・64・128・256・512・1024px、iOSの1024pxで背景 #121314、輪郭、余白、角、α値を維持。旧色からの輪郭の補間誤差は最大1階調。[全11登録](Evidence/icons.log)と[3 SDKのコンパイル済み資産](Evidence/launch/compiled-assets.log)を確認。16pxは展開ツールの再変換差を避けてic04のARGBを直接復号し、256画素が候補と一致。iOSの120・152pxも不透明で指定色を確認。[Mac原寸](Workspace/App/Assets.xcassets/AppIcon.appiconset/Mac-1024.png) ／ [iOS原寸](Workspace/App/Assets.xcassets/AppIcon.appiconset/Icon.png)

**4　起動時の /Λ**
[ScopeView.swift](Workspace/App/ScopeView.swift)の既存の正式2図形を使用。静止時の全10頂点を維持し、左斜線→Λ左脚→右脚の順に、経過時間に応じて塗りの範囲を伸ばす。描画0.76秒、静止0.04秒、終了時フェード指定0.12秒。旧来の1.02秒固定待機を除いた。認証の確認は並行して開始し、認証エラーや状態変化を優先する。クリック・タップで省略可能。同じセッションのウィンドウや再ロック時に再生しない。Reduce Motion時は静止した完成形を0.12秒表示する。通常画面の静止マークは従来通り。

| Mac専用ホストの条件 | 認証欄までの観測値 |
|---|---|
| 通常、別プロセス、初回設定 | 847ms、849ms、848ms |
| 同じセッションの新しい画面 | 7ms、演出なし |
| Reduce Motion | 159ms。4コマが完成画像と同一 |
| 認証エラー | 9ms。最初から再確認ボタンを表示し2欄を無効化 |
| 演出中にクリック | 解放の85ms後には入力欄。再ロック後の3枚も通常の入力欄と同一 |

[連続133枚の計測](Evidence/launch-ui-99e5ac09-20261227-105928-12960.log)と[操作8枚](Evidence/launch-ui-interaction-20261227-110125-13699.log)はMacの実SwiftUIを隔離ホストに載せ、認証・ストアを合成したもの。時刻の起点はホスト内の認証確認開始。実ログイン、端末の起動時間、GPUでの透明度の補間は未測定。[描画の数値検査](Evidence/launch/geometry.log)は5種類のサイズで各1,001時点。APNGは撮影済みの認証欄の静止時間を含め1.403秒、42枚を元の撮影間隔で再生する。

## 回帰・保存・ビルド

| 項目 | 統合版の結果 |
|---|---|
| [Debug](Evidence/launch/independent-debug-full.log) ／ [Release](Evidence/launch/independent-release-full.log) | 各221件中217件合格。追加13件は全部合格。LAN3件失敗と1件スキップが残る。既存208件は同じ制作環境の前版と名前・結果が一致 |
| [LANを除く両構成](Evidence/launch/suite-status.log) | 各215件全合格。[メモリ内の補助](Evidence/launch/supplement-status.log)も各4件全合格。実通信は保留 |
| [合成データの保存](Evidence/launch/archive-replay.log) | 初期と移行後の各3プロセス。各2回の再起動で3 IDと保存ファイルが不変。既存2 ID、元報告、削除印を維持 |
| [Mac](Evidence/launch/build-macosx.log) ／ [iPhoneOS](Evidence/launch/build-iphoneos.log) ／ [Simulator](Evidence/launch/build-iphonesimulator.log) | 3 SDK成功。Macと実機SDKは未署名、Simulatorのみ署名検証。Bundle IDとチームは変更なし |
| [配布物](Evidence/launch/package.log) | ソース・一覧・検査コード計70件。展開後に全バイト一致。人工的に破損させた一時コピーの受付を拒否 |

## 続けて確認すること

制作環境では[有効な署名IDが0件](Evidence/signing-status.log)、[Simulator接続拒否 Code 61](Evidence/launch/sim-retry.log)、[ローカルTCP待受拒否](Evidence/loopback.log)。署名付きアプリでの起動・認証・通し操作、端末上のアイコン、iOS実画面・入力・再起動・Reduce Motion、実LANの4件は未確認。幅390ptの2枚はMac上の補足検査。通常版の更新には進んでいない。

[再検収手順](DOT.md)に初期・移行済みの専用Simulator版と判定条件を添えた。検査入力は[最終一覧](production.sha256)に固定し、[全体の整合性](Evidence/launch/audit.log)を照合した。
