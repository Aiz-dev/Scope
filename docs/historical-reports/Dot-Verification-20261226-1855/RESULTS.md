> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Dotによる独立再検収（2026-12-26 18:55 JST開始）

対象: Scope Lab モーション候補 `2652b49d6bd59ef3041cbdc683ae3664aec002f95b2e94750be6e1657a179623`。
通常版、原本、候補ソース、既存データには変更していない。署名・配布は未実施。

## 実行結果

|対象|Debug|Release|
|---|---|---|
|Build30 全テスト|44/44|44/44|
|候補 全テスト|115/115|115/115|
|Build30 LANSyncTests|6/6|6/6|
|候補 LANSyncTests|6/6|6/6|

すべて失敗ゼロ・スキップゼロ。候補54ファイル、Build30 31ファイルを保存されたSHA-256一覧と照合した一時コピーで実施。LANはMac内のloopback (127.0.0.1) 実通信であり、実際のMacとiPhoneの往復ではない。元のCodex実行で生じた待受権限エラーはこの環境では再現しなかった。各 `*-full.log` と `*-debug.log` / `*-release.log` が証拠。

Simulatorの一覧取得に成功し、物理iPhone 14もペアリング済みとして認識できた。実機への導入・操作・署名、端末間通信、新規属性共有の実装と検証、通常版への反映は未達。

## iOS Simulator起動（18:59 JST）

新規の専用iPhone 17e / iOS 27.3 Simulatorに、候補の署名なしビルド（Bundle ID `local.devpost.notebook.sandbox20261226`）をインストール・起動できた。実際のiOSログイン画面は `iOS-Simulator-start.png`。ただし「キーチェーンを開けません。端末のロックを解除して再試行してください。」と表示され、ログイン後の機能・モーションは未検収。署名なしビルドに起因する可能性があるが原因未確定。認証を回避せず、適切な署名/Keychain設定で隔離版を再検証すること。画面下は `Scope v0.1 · Build 30` のままなので、検証版として明確に区別できる表示も推奨。実機側にインストールしていない。検証用Simulatorは停止し、他のSimulatorには触れていない。
