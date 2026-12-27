> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Dotによる独立再検査（2026-12-26 22:14 JST）
対象: Scope 1.0 Build 33 / 6914d63e2b870bff09b701f0c0bd6dc27b50d59fba2ca09aeb9619617312ddd0。
- ソース配布物と63ファイルのハッシュを再照合。既存Mac Build32の署名を確認。
- Debug・Release各168/168（失敗0・スキップ0）。各LAN6件・管理同期8件も全件成功。ログはLogs/。
- Mac Release・iPhone Debugの正式署名・既存同一Bundle ID、Team、Build33、1.0を検証。iPhone用プロファイルは接続済み対象を含み、12/31 18:22 JSTまで有効。Signed/ に候補を保存。署名済みアプリのハッシュは signed.sha256。
- 独立した検証用IDとデータフォルダへ変更したMac/Simulatorの派生ビルドを作成（製品候補自体は変更していない）。Simulatorで起動し、初回認証欄とBuild33表示を確認した（Screens/simulator-initial.png）。Mac派生版起動はウインドウ生成まで確認。操作・初回認証以降と再ログインは未完了。実機の同期・操作も未確認。
- 通常版は両端末ともBuild32。Mac停止時に既存アプリ・ソース・データ・設定を複製しハッシュ一致。iPhone最新アプリ領域の複製はファイル保護により停止。解除後に新規コピーを2回採り照合する。通常版の更新・実データ初期化は未実施。ユーザーが自分で実機確認を希望しているため、更新承認待ち。管理初期化は更新後のログインと旧データ保全を確認してから別途承認を得る。

## 22:16 JST 更新承認後
Mac Build33正式版を導入し、ソース63ファイルを候補と照合。旧版・旧ソース・保存データ・設定は保全済み、導入直後の保存データ設定は保全物と全件一致。iPhoneはロックにより最新コピー未完のためBuild32維持。旧端末との同期や管理初期化は行わない。

22:17 JST: iPhoneの最新アプリ領域を二重取得し照合、Build33更新、初回起動前のアプリ領域一致。実機ログイン・操作・同期は本人確認待ち。初期化なし。
