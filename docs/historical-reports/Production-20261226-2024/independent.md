> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Build 31　独立Verifierの判定

2026年12月26日 JST。独立担当から受領した判定を統括が記録。独立担当は実データ・退避本体を開かず、ソース、試験、結果ログを照合した。実端末の再操作は行っていない。

## P4　合格した範囲
- [通常候補](production.sha256)53件、[元のLab](../iOS-Interaction-20261226-2005/verified.sha256)54件、[現行原本](Evidence/original-final.log)31件一致。独自比較でビルド対象20件の欠落・重複なし。原本のビルド設定との差はDebugとReleaseのBuild番号だけ。統合検査を独自に再実行し19/19合格。
- 既存の設定キー6件、Keychainサービス・アカウント・アクセス属性と照合処理、保存先が一致。読取異常、既存値の不正長、初回設定中の既存値出現では処理が止まる。更新・削除なし。[模擬ストア](Evidence/mock-auth.log)7件と[旧新版の往復](Evidence/auth-bridge.log)を照合。
- [架空記録](Evidence/restore-bridge.log)の保存・再読込・復元、[実記録の複製](Evidence/compatibility.log)で既存JSON・設定・ファイルを維持。実際の通常版での再ログイン・保存は含まない。
- 2652b49dとBuild 31のPackage.swift、Sources 8件、Tests 17件、両構成の終了した試験名115件が一致。[照合表](Evidence/parity.json)。既存同期処理は原本と同じ。新規の学習概要・担当・予定・活動の転送は未実装。端末ごとに「今日」の表示が異なり得る。

## 差し戻しと再検収
バックアップが設定サービスとファイルの不一致を検出しても成功終了する点を差し戻した。実際の[事前コピー](Evidence/backup.log)は一致していた。Developerが[コピー前後の型と値の必須検査](Validation/snapshot.py)を追加し、不一致や読取不能で採用を停止。[修正前](Evidence/snapshot-red.log)から[修正後](Evidence/snapshot-green.log)は合成8/8。独立担当は型・内容の違いの検出とキー順の違いの許容を独自に照合し、53入力の過不足・リンク・変更も再確認。追加の修正要求なし。Build 31のソースは固定したまま。

## P5　配布不可
現環境のDebug/Releaseは各111件成功・3件失敗・1件スキップ。端末間通信は未判定。旧Mac版の信頼検査が完了せず、Macは証明書・秘密鍵、iPhoneは適合するプロファイルを利用できない。双方の停止時の復元元、署名、既存認証、再起動、保存と相互同期の確認を残す。既存利用者に初回設定が出たら入力せず停止する。
