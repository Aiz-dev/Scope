> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 署名検証前の独立判定
12月26日 19:02 JST　判定担当 [agent role]、記録担当 /root
独立担当は保存済みソースのXCTestCaseとその拡張を読み、実行対象名・開始・成功を重複も含めて照合した。元の31件、候補54件、Dotの検査出力、保存パッケージに不一致はなかった。Dotが別環境で実行し、独立担当は証拠を検査した。
- 0.9・0.10　Build 30はDebug・Releaseで各44件合格。
- 8.0a・M3.3　候補は旧44件と追加71件の計115件が両構成で合格。各3 SDKの署名なしビルドは以前の記録に成功あり。
- M4.1　両版両構成で各6件合格。LANSyncTests.swiftで明示している127.0.0.1のTCP・日報・メモ・計画が4件。残る2件はメモリ再送と旧形式の読み出し。実機間は別の未完項目。
- 全件ログの構成を判別した根拠はDotの実行文書とファイル名。LAN単体にはビルド行もある。candidate-audit.jsonは前回の制作側集計と同一。試験対象の記録として区別した。
- M4.2〜4.4　Simulatorの初回画面ではキーチェーン取得エラー。認証後の動作と実機は保留。

[照合結果](dot-verified.json)　[Dotの記録](../Dot-Verification-20261226-1855/RESULTS.md)　[起動画面](../Dot-Verification-20261226-1855/iOS-Simulator-start.png)

## 認証の差し戻しと再検収
19:11の一次判定は4f7e0070の再試行が不合格。確認中に入力できる点と、保存状態の切替を通常の入力ミスと判定する点を指摘。検査用に[途中版](Prior-4f7e0070/retry.sha256)を保存した。
19:14の二次判定で4bc22b48のS2.1、S2.2は合格。[agent role] は54件と署名生成物19件のハッシュ、2ファイルの差分、両方の署名と埋め込み権限、検証用ストアがアプリに混ざっていないことを独自に確認した。[テスト実装](Validation/AuthCheck.swift)と[7項目の成功記録](retry-green.log)を照合した。認証用の記録を確定できるまで両欄を無効化し、パスワードを再確認の全3経路で消去。照会後に記録の有無が変化したときは保存と通常の認証失敗処理の両方を行わず再確認に戻る。実際の入力エラーの扱いは維持した。
独立担当はアプリ起動・キーチェーン照会を行っていない。実環境での認証・実機検収は未完了。

## 19:21の専用Simulator起動画面　4bc22b48
判定はS2.3合格。Dotが更新インストールと起動を実行した。独立担当 [agent role] は[画像](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-start.png)を直接確認し、[画像のSHA-256](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-start.sha256)、Simulator用10件、認証に関わるソース2件を照合した。[Dotの実行記録](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-start.md)では更新後の実行ファイルも一致。入力、登録、認証は行っていない。
[ScopeLock.swift](Workspace/App/ScopeLock.swift)の18・45〜50行と[ScopeView.swift](Workspace/App/ScopeView.swift)の145・152〜158行から、画面の「初回パスワードを設定」は、対象の既存記録が見つからず初回設定が可能になった状態と整合する。エラーと再確認ボタンは非表示。以前のエラーの原因は断定できない。実際のキーチェーンへの登録、終了後の再ログイン、ホーム、端末間の同期は未検収。

## 19:55　署名済み4bc22b48の認証と再ログイン
実行はDot。独立担当 [agent role] が[実行記録](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.md)、初回・完全終了後・再ログイン後の実画像3枚、[SHA-256](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.sha256)、ソース54件、Simulator用の署名済み10件を照合した。独立担当による認証操作やキーチェーンの読取りは行っていない。

- S2.4 合格。初回登録後、検証版の「今日の開発」、進捗0/0、下部5タブが表示された。
- S2.5 合格。完全終了の終了値0とPID 50245から50757への変更、同じ一時パスワードでの再入力はDotの記録による。再起動時は「パスワード」と両方の空欄が表示され、認証後はホームへ復帰。画面にエラー、欠け、重なりは見当たらない。
- S2 合格の範囲は、S2.1〜2のテストによる再試行確認と、S2.3〜5の専用Simulatorでの起動・認証。[ScopeLock.swift](Workspace/App/ScopeLock.swift) 13–20、45–49、96–110行と[ScopeView.swift](Workspace/App/ScopeView.swift) 64–78、145–158行に整合。旧版の原因特定と実障害時の復帰は未測定。
- M4.3・8.2は部分合格。空のホームでは総合と3活動に0/0が並ぶ。空状態の説明には重複があり、改善候補とする。小画面と認証後の入力・保存・動きは別途検収。物理iPhoneとMacを含めない。

統括が[2枚の画素比較](home-compare.log)を追加。1170×2532の全2,962,440画素をsRGBで比較し、差分1,853画素は時計領域内のみ。通常版原本31件を再計算し[Dotの結果](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-original-after-auth.txt)と照合した。
