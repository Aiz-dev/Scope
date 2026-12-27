> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope通常版　Build 31の移行判定

2026年12月26日 JST　[実行計画](../PLAN-Scope-20261226-1716.md)　[独立判定](independent.md)　[移行・復元手順](RESTORE.md)　[21項目の現況](CHECKS.md)

**本番への反映は停止中。** 移行は本人承認済み。Macの通常版はBuild 30のまま。iPhoneの現物は未照合。今回の交換、実データへの書込み、認証の変更、同期、切り戻しはない。通常版の起動先はMacで ~/Applications/Scope.app、iPhoneでホームの「Scope」。Build 31をいずれの実機でも起動できたという記録はない。

## どこまで準備できたか

[Dotで全件合格した版](../Dot-Verification-20261226-1855/RESULTS.md) 2652b49d → [認証合格版](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.md) 4bc22b48 → [読み上げ用属性の2ファイル修正](../iOS-Interaction-20261226-2005/changes.diff) 1acaa6c9 → [通常版の作業用コピー](Workspace/) Build 31。最終の2段階は静的検査・コンパイルと限定試験まで。候補IDはソース一覧のSHA-256先頭8文字。

**固定候補 b72e0314**　[ソース53件](production.sha256)　[ローカル用アーカイブ](Scope-31-b72e0314-source.tar.gz)　[展開照合](Evidence/package.log)　[SHA-256](package.sha256)

- 学習の履修・自力説明・自力実装・復習、開発の担当・活動・予定、確認式の報告取り込みと重複防止、メモ・下書き、画面とモーション、動きの低減に対応する実装を統合。タスクの選択情報も修正した。ビルド設定・起動先は通常版のScope、local.devpost.notebook、既存チーム、既存の保存先・設定・手動Wi-Fi同期を維持。Labのテスト用起動処理・架空の保存領域・パスワードは導入しない。
- **端末間の共有範囲**　従来の日報・メモ・案件計画と、本人が既存計画へ採用したタスク名は既存の手動同期対象。確認済みの学習概要とタスクの担当・活動・予定を共有する方針は将来の合意分で、今回の同期範囲は拡張していない。これらが端末別のため「今日」の件数が異なる場合がある。報告原文・下書きは端末内に保持。
- アーカイブはソース53件、固定一覧、[再検査用スクリプト](Recheck.py)のみ。導入用の署名済み実機アプリではない。バックアップは別の非公開フォルダ。README.mdは旧版の履歴資料として保持している。

## 検収結果と証拠

|項目|結果|
|---|---|
|現行の保全|[Macの事前コピー](Evidence/backup.log)はアプリ、原本、DevPost全体、設定のコピー前後と内容が一致。[空の隔離先へ全体を復元](Evidence/restore-rehearsal.log)して照合。[元の31件](Evidence/original-final.log)も一致。[20時40分の最終照合](Evidence/unchanged.log)で現行Macアプリ、原本、DevPost、設定ファイルと設定サービスの型・値に変更なし。停止時バックアップ、iPhoneの保全、端末固有の認証の復帰は残る|
|データ互換|[実データ複製](Evidence/compatibility.log)で30→31→30→31の再読込と再エンコード、設定と下書き復旧を検査。既存ファイル不変。[架空データ](Evidence/restore-bridge.log)の保存、再起動相当の再読込、復元も成功|
|認証|[Dotの3画像](Evidence/dot-auth.log)と記録を照合。4bc22b48の専用Simulatorで初回登録、完全終了、新規プロセスの空欄、同じ一時パスワードによる再入室、ホーム復帰。通常版の[模擬認証](Evidence/mock-auth.log)と[旧新版の往復](Evidence/auth-bridge.log)も合格。本人の既存Keychainでの確認は未実施|
|構成・回帰|[修正前](Evidence/developer-red-actual.log)8/19→[修正後](Evidence/integration.log)19/19。[バックアップ処理](Evidence/snapshot-green.log)8/8。[再検査の入力・ログ判定](Evidence/recheck-guards.log)13件。最後の13件は記録を使った判定処理の試験|
|画面・操作|[専用Simulator](../iOS-Interaction-20261226-2005/Simulator.md)で開始2/5、完了3/5、取消2/5、かな変換中の閉じ直し、途中挿入と保存、報告の取消・確定・重複防止、動きの低減と文字拡大を観察。[ホームの連続完了・取消](Evidence/home.log)、[モーション](Evidence/motion.log)、[選択属性](Evidence/traits.log)はBuild 31で内部検査。修正後の実画面、VoiceOver、小画面、実機は未確認|
|Dot既存検証|Build 30は各44/44、2652b49dは各115/115、双方のLAN各6/6。[Debug](../Dot-Verification-20261226-1855/candidate-debug-full.log)・[Release](../Dot-Verification-20261226-1855/candidate-release-full.log)。Mac内のループバック通信|
|今回のBuild 31|[Debug](Evidence/debug.log)・[Release](Evidence/release.log)は各115件中111成功、3失敗、1スキップ。非LANを再試験し[Debug](Evidence/debug-offline.log)・[Release](Evidence/release-offline.log)各109/109。LAN各2/6成功。日報・メモ・計画でCancellationError、TCPは待受権限のためスキップ。Dotとの[26ファイル・試験名の一致](Evidence/parity.json)を確認。今回の全件合格は未達|
|ビルド|署名なしの[Mac Release](Evidence/macosx-compile.log)・[iPhone Debug](Evidence/iphoneos-compile.log)はコンパイル成功。[Simulator](Evidence/iphonesimulator-signed.log)はローカル署名検査成功。Build 31の起動は未実施|
|通常版の署名|[Mac](Evidence/macosx-signed.log)は既存チームの証明書と秘密鍵が利用できず、[iPhone](Evidence/iphoneos-signed.log)は対応するプロファイルが利用できず、双方終了65。旧Macアプリの検証はCSSMERR_TP_NOT_TRUSTED。証明書の失効を断定する材料はない|
|実機への導入|[20時38分の設置先照会](Evidence/preflight-end.log)で通常版のコード、アプリ、保存先は書込不可。[端末と署名の照会](Evidence/devices-end.log)でCoreDeviceに接続できず、利用可能な実iPhoneと署名IDは0件。両端末への導入・起動・再ログイン・保存・再起動・実機間同期を保留|

## 再開場所

許可されたMacで [移行・復元手順](RESTORE.md) の先頭から進める。本人の再承認、パスワードの共有は不要。検証ログやアーカイブを外部へ送付しない。現行版で初回パスワード設定が出た場合は登録せず停止する。
