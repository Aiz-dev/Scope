> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope 1.0 Build 36　独立再検収

2026年12月27日 JST　対象は `99e5ac093d87b8266732413b9a9ae3120858153619fedc0625a988b9c7ff27e9`。実機の指摘2件、正式AppIcon、起動演出は検査した範囲で合格。**通常版の導入判定は保留**。制作環境で実行できない検査は[Dotの手順](../DOT.md)に残した。

## 担当と検査方法

設計は `[agent role]`、学習ロジックと追加試験は `[agent role]`、画面の試験用ホストは `[agent role]`。統括が学習画面・起動演出・アイコンを統合し、固定入力で回帰、合成ファイル、ビルド、配布物を検査した。本記録は実装に参加していない読取専任 `[agent role]` の最終判定と証拠の対応を統括がまとめたもの。

独立Verifierは読取権限内でソースの差分、各試験名の対応、ログ、検査に使った入力、撮影PNG、合成アーカイブ、アプリの実体と署名を別に突合した。SwiftUI操作・書き込み試験は隔離ホストの記録を検査した。独自のPNG・ARGB復号、`diff`、`cmp`、`shasum`、`assetutil --info`、`codesign --verify --deep --strict`、アーカイブメンバーの比較を使用した。署名済み通常アプリを操作した結果は含めていない。

## 差し戻しと再検収

| 状況 | 追試と判定 |
|---|---|
| 旧版で未確認のU01が学習済み扱いになり、削除後も案内が消えた | [旧実装の失敗](core-red.log)と[旧画面](recovery-ui-red-20261227-104519-3661.log)で再現。復旧後は0/3、体系30分、実践40分、復習20分の順。[最終Mac操作](recovery-ui-check-20261227-105725-11417.log)の23枚を含む41ハッシュを照合 |
| 一覧で後から補ったU01が末尾に出る | [初稿](first-dbfd575a/unsorted.png)から表示順だけを変更。[修正版](../Screens/Recovery/check-Mac-today-board.png)は01→02→03で既存IDを維持 |
| 未確認U01の復元で、次の文が空のU02や当日のU02予定が隠れる恐れ | [追加検査](core-focus-red.log)を経て、進行中の単元・既存の行動優先を再確認。履修や習得を自動付与しない |
| 同じ単元の別IDの空欄記録で先行成果や次の作業が隠れる | [修正前9箇所の不一致](core-history-red.log)を確認。[修正後58件](core-history-green.log)と[最終版の13件](../Workspace/Tests/PostCoreTests/OpeningRecoveryTests.swift)を照合。訂正・削除済みの成果は遡って復活させない |
| 保存・再起動 | [合成アーカイブ実測](launch/archive-replay.log)で初期・移行後それぞれ3プロセス。同じ3 ID、2回再起動後も保存バイト一致。旧スナップショットの更新を拒否。削除印・原報告・復元、休養と予約の保護を確認 |
| AppIcon | [全11登録](icons.log)と[実ビルド](launch/compiled-assets.log)を別方式で再照合。Macのicnsに含まれる4表現は元画像と一致。16pxは半透明48画素を含む256画素を直接比較。iOSは不透明 |
| 起動時の正式 /Λ | 中間候補a4aa6abcから変更したのはScopeView.swiftだけ。[旧79枚と新133枚](launch-ui-audit-99e5ac09.log)を確認。新しい通常起動でマークの見える24コマを独自復号した。#B6C9E9 の完全一致は40→4,902画素で後退なし。全コマで正式な輪郭の1px外に出た画素は0。測色で±2階調を認めるホストの集計とは別計測 |
| 動きを減らす・再ロック・クリック | [4コマの静止](launch-ui-99e5ac09-20261227-105928-12960.log)は通常の完成ロゴと同じSHA。初回847ms、別プロセス849ms、初回設定848ms、同一セッション7ms、Reduce Motion 159ms、合成エラー9msで認証欄を採取。[追加8枚](launch-ui-interaction-20261227-110125-13699.log)も一致。クリック解放85ms後には入力欄を確認。再ロック後の3枚は通常入力画面と同一。SECURITY CLEARANCE と ACCEPTED は合成した表示状態で確認 |
| 検査用プレビュー | [Launch.png](../Launch.png)は実測間隔通りの42コマ。画像は900×640、1回再生、入力欄を含め1.403秒。[全コマを再復号](launch/preview.log) |
| 固定ソースとアプリ | [全照合結果](launch/audit.log)。3 SDKのビルドに成功。ソース4e7ac7cdの70ファイル、専用Simulator用128f86e0と73b149b9の各10ファイル、専用ID、arm64とx86_64、Simulator用署名を実物と照合 |

## 残る判定

- Debug・Releaseで各221件中217合格。追加13件はすべて合格。既存27ファイルは未変更、全208件は同じ制作環境のBuild 35と各結果が一致。LAN3件でCancellationError、待受権限で1件スキップ。非LAN215件とメモリ内4件は各構成全合格。TCPによる同期の判定は[保留](launch/suite-status.log)。
- MacとiPhoneOSは未署名。Simulatorは[Code 61](launch/sim-retry.log)。実iOS、端末でのReduce Motion、正式署名付きの認証・通し操作、GPUでのフェードと実機でのアイコン表示は未確認。認証状態を合成した試験では入力・送信していない。
- Developerへの未解消の重大な指摘はなし。従来のREADMEとコメントの出典は旧図形の履歴。今回使用した /Λ の根拠は[正式な描画コード](../../Dot-Production-OfficialBrand-20261226/RenderIcon.swift)と[変更した1行](renderer.diff)。
