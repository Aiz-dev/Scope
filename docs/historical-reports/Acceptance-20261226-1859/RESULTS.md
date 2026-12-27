> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope Lab　署名・認証・端末の再検収
2026年12月26日 JST　[実行計画](../PLAN-Scope-20261226-1716.md)　[Dotの記録](../Dot-Verification-20261226-1855/RESULTS.md)　[独立判定](independent.md)

**通常版への移行は保留。** 提示した候補を反映する本人の承認は受領済み。認証後の実機検収、端末間の通信、復元確認が残る。通常版のアプリ・ソース・実データ・署名・認証・端末設定を変更していない。

## 19:55の更新　専用Simulatorの認証合格

[実行記録](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.md)　[初回ホーム](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-home-initial.png)　[再起動直後](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-restart-before-login.png)　[再ログイン後](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-home-relogin.png)　[3画像のSHA-256](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.sha256)

19:24〜19:28にDotが専用iPhone 17e / iOS 27.3 Simulatorで検収。初回登録後に完全終了し、新しいプロセスで通常の認証欄が現れ、同じ一時パスワードでホームに復帰した。2枚のホームで[画素の差](home-compare.log)は左上の時計だけ。独立VerifierはS2.4・S2.5と、既存の再試行試験を含むS2を合格と判定。旧版での障害原因や実障害からの復旧操作は未確定。[Dotの原本照合](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-original-after-auth.txt)と制作側の再計算で通常版の原本31件一致。パスワードは検収記録に含めていない。

[19:53のCLI照会](devices-after-auth.log)では端末サービスへ接続できず、USB一覧にもiPhoneが出なかった。Device Hubには専用SimulatorとiPhone 14の項目があり、専用Simulatorで「検証版」「今日の開発」とタブ5個を直接確認した。物理端末は操作していない。

## 19:21の更新　署名済みSimulator版の初回設定画面まで合格

Dotが専用iPhone 17e / iOS 27.3 Simulatorに修正版を更新インストールして起動した。[修正版の画面](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-start.png)には「初回パスワードを設定」と「Scope Lab v0.1 · Build 30」が表示されている。[旧画面](../Dot-Verification-20261226-1855/iOS-Simulator-start.png)のエラーと再確認ボタンは表示されていない。[実行記録](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-start.md)と[独立検収](independent.md)を参照。

この時点ではIDとパスワードは未入力。[制作環境では再照会しても接続できなかった](simulator-booted-local.log)。

## 検証対象を区別する

| 対象 | 状況 | 記録 |
|---|---|---|
| 2652b49d | 前回のモーション候補。Dotが全テストに合格。署名なしの専用iPhone 17e Simulatorでログイン画面に到達し、キーチェーン読取で停止 | [実際のiOS Simulator](../Dot-Verification-20261226-1855/iOS-Simulator-start.png) |
| 4f7e0070 | 途中版。署名の検査は合格。認証状態の切替に2点の差し戻し。以降の検収には使わない | [保存一覧](Prior-4f7e0070/retry.sha256) |
| **4bc22b48** | 認証の再試行を修正した現在の隔離候補。前回のモーション候補と比べて変更はScopeLock.swiftとScopeView.swiftの2ファイル。PostCore、Tests、プロジェクト設定は同一 | [差分](changes.diff)　[54件](verified.sha256)　[署名済み19件](signed.sha256) |

### 検証用ファイル

[Simulator用ZIP](Packages/ScopeLab-4bc22b48-Simulator.zip)　[Mac用ZIP](Packages/ScopeLab-4bc22b48-macOS.zip)　[ソース](Packages/ScopeLab-4bc22b48-source.tar.gz)　[署名用プロジェクト](Workspace/DevPost.xcodeproj)　[チェックサム](packages.sha256)

両方のZIPを別フォルダに展開し、アプリ内の全ファイル、署名、表示名とBundle IDを照合した。ソースも全件一致。[展開後検査](restore-artifacts.txt)　[ソースの復元](restore-source.txt)。Mac版とSimulator版は各環境でのローカル署名用。物理iPhone用のインストールファイルはない。

## Dotの全件試験

[試験名単位の再集計](dot-verified.json)と[照合処理](Validation/dot.py)。各行の試験名ごとに開始と成功各1件、失敗とスキップ各0件。独立Verifierがさらに保存ソースから全試験名を抽出して確認した。

| 試験 | Debug | Release |
|---|---|---|
| Build 30 全件 | [44/44](../Dot-Verification-20261226-1855/baseline-debug-full.log) | [44/44](../Dot-Verification-20261226-1855/baseline-release-full.log) |
| 2652b49d 全件 | [115/115](../Dot-Verification-20261226-1855/candidate-debug-full.log) | [115/115](../Dot-Verification-20261226-1855/candidate-release-full.log) |
| Build 30 既存LAN | [6/6](../Dot-Verification-20261226-1855/baseline-debug.log) | [6/6](../Dot-Verification-20261226-1855/baseline-release.log) |
| 2652b49d 既存LAN | [6/6](../Dot-Verification-20261226-1855/candidate-debug.log) | [6/6](../Dot-Verification-20261226-1855/candidate-release.log) |

6件は全件試験にも含まれる。TCP、日報、メモ、計画はMac内の127.0.0.1で実通信。ほかはメモリ上の再送と旧形式の互換性。Dotのcandidate-audit.jsonは18時台の制作側集計と同一で、上の再試験ログとは別。19:10の途中版で同じPostCoreを制作側で再実行した際は、標準のパッケージ読込が制限され、既存の検査手順で実行した[Debug](final-debug.log)・[Release](final-release.log)は各111成功、同じLAN 3失敗・1スキップ。Dotの成績は書き換えていない。最終修正版の画面や端末認証が115件に含まれるとは扱わない。

## 署名と認証

- [Simulator](signature-simulator.json)と[Mac](signature-mac.json)はローカル署名を厳密検査。両方とも表示名 Scope Lab、IDは local.devpost.notebook.sandbox20261226。Simulator実行ファイル内でLab用の application-identifier を確認。元の制作側の署名なし生成物はこのセクションを持たなかった。[生成物の比較](simulator-comparison.log)。旧版をDotが起動した際にはOSStatusが出ていないので原因は確定していない。
- iPhone用は[SDKコンパイルのみ成功](compiled-only.log)。[開発署名ビルド](Verified-iphoneos.log)はLab専用プロビジョニングプロファイルを利用できず終了65。Macの開発証明書も[検出できなかった](Workspace-macosx.log)。新規登録や通常版の署名の流用は行っていない。
- 19:08に本人の接続後、[USBでiPhoneを検出](devices-usb.log)。このセッションのCoreDeviceServiceとCoreSimulatorServiceに接続できず、[Xcodeの接続先](destinations-safe.txt)にも実機とSimulatorが出ていない。Dotによるペアリング済みiPhone 14の確認と区別した。画面操作ツールはXcode・署名済みScope Labを自動承認の段階で拒否。理由はアプリ利用が未承認との表示まで。Simulatorはアプリを認識できなかった。
- 認証エラーの種類と番号、Scope Labの表示を追加した。利用不可・照合中に入力を受け付けず、再確認でパスワードを消去する。初回と通常の状態が切り替わったら上書きせず再確認へ戻す。[失敗試験](retry-red.log)　[状態切替の失敗試験](state-red.log)　[修正後の7項目](retry-green.log)。検証用のメモリに置き換えたのはテストコンパイル中のKeychain API 2箇所だけ。署名済みアプリは通常のSecurity APIを使う。
- [Macの別サービス読取試験](read-mac-retry.log)ではOSStatus −50で停止し書き込んでいない。iOSで同じ値を観測した事実はない。追加のMac画面外検査は2回とも[検証用プログラムのAppKit初期化中に終了](screen-diagnosis.txt)。Mac修正版の画面は未撮影。
- [架空記録の復元試験](bridge-retry.log)で旧版→候補→旧版→候補の読み書き、バックアップ展開後の再読込に合格。初回は一時フォルダの安全確認で停止し、条件を満たす新しい空のフォルダで再実行した。[開始時](original-check.txt)・[終了時](original-end.txt)の原本31件が一致。実データは照会・コピーしていない。

## 前回の21項目の更新

| ID | 今回の結論 | 証拠、次に確認すること |
|---|---|---|
| 0.9 | 合格 | [DotのBuild 30 Debug](../Dot-Verification-20261226-1855/baseline-debug-full.log) |
| 0.10 | 合格 | [DotのBuild 30 Release](../Dot-Verification-20261226-1855/baseline-release-full.log) |
| 1.12 | 未完 | [提示済みの画面](../Motion-20261226-1815/Review.html)を超える未確定意匠・操作は未確認 |
| 3.23 | 部分合格 | [実装処理の確認](../Motion-20261226-1815/Evidence/render.log)。実機による同じ操作が残る |
| 7.6 | 未測定 | [Labの通信は停止中](Workspace/App/LabEnvironment.swift)。MacからiPhoneへ |
| 7.7 | 未測定 | [USB接続確認まで](devices-usb.log)。iPhoneからMacへ |
| 7.8 | 未測定 | [ループバック合格](dot-verified.json)。実機同士で再同期差分ゼロを確認 |
| 8.0a | 合格 | [Dot両構成全件](dot-verified.json) |
| 8.0b | 部分合格 | [ローカル署名検査](restore-artifacts.txt)。iPhone実機署名・UIが残る |
| 8.2 | 部分確認 | [17e Simulatorの認証とホーム](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.md)。小画面が残る |
| 8.3 | 部分合格 | [Macのv3照合対象](../Motion-20261226-1815/Screens/Mac.png)。実機比較が残る |
| 8.5 | 部分合格 | [動きの低減の内部試験](../Motion-20261226-1815/Evidence/frames-all.log)。OS設定、読み上げ、文字サイズ未確認 |
| 8.6 | 未測定 | [検証枠の停止](screen-diagnosis.txt)。Mac物理入力が残る |
| 8.7 | 未測定 | [iPhone署名不能](Verified-iphoneos.log)。フリックと変換が残る |
| 8.8 | 部分合格 | [TextKit](../Motion-20261226-1815/Evidence/render.log)。実際の変換途中の移動と保存が残る |
| 8.9 | 未測定 | [実機未接続](devices-usb.log)。Lab同士だけでQRから手動Wi-Fiまでを検証する必要あり |
| 9.4 | 部分提出 | [署名済みiOS Simulatorのホーム](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-home-relogin.png)。MacとiPhoneの実機画面が残る |
| 9.5 | 部分合格 | [架空記録の復元](bridge-retry.log)。通常版の実データ復元は未実施 |
| 9.6 | 本人承認済み | [同じPLANの承認記録](../PLAN-Scope-20261226-1716.md)。合格条件を維持 |
| 9.7 | 反映前 | [原本31件維持](original-end.txt)。実機検収未完のため保留 |
| 9.8 | 反映前 | [隔離検査](isolation.log)。反映後に認証・保持・操作を検収 |

4件完了、17件未完。追加でM3.3とM4.1はDotによる各試験の範囲で合格、M4.2〜4.4は未完。

### 再開地点
[許可環境での検収項目](CHECKS.md)を参照。本人が決めた将来の手動共有は確認済みの学習概要、タスクの担当・活動・予定に限定する。報告原文と下書きは端末内に保持する。今回の隔離版では対象を拡張していない。資格情報の書き出しや通常版への通信は行わない。
