> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 独立検収記録　12月26日 JST

独立担当は [agent role]、統括・隔離試験の実行は /root、ホーム・タスクの実装は [agent role]、境界の設計確認は [agent role]。以下は独立担当からの判定を統括が記録したもの。独立担当は候補と証跡を編集していない。

## 1回目　候補 2fb0a78a
- 前回51、今回54、原本の保存アーカイブ31件の一致。アプリ内の送受信防止と保存先の分離を照合した。独立実行は読み取りだけで可能な検査に限定。xctestのToday 16件、Learning 9件、Report 13件、旧メタデータ1件はDebug・Releaseとも39件成功。チェック用バイナリ、描画された画像のバー幅、画像ハッシュも直接検査した。
- 入力の確定、報告の未確認・取消・登録、各1件での再起動、通常と低減の反応はMac内テスト範囲で合格。実際の入力機器・OS設定は未測定。
- 初回に容量不足を返す試験を追加要求。失敗処理後に画面外描画が停止したため、報告登録のエラー経路を不合格として差し戻した。[初回](failure-initial.log)と[エラー直後の状態を出力した再現](failure-second.log)を参照。実機上の同一現象は未確認。先行候補は[アーカイブ](prior/ScopeLab-2fb0a78a.tar.gz)と[一覧](first-candidate.sha256)で保全した。

## 2回目　候補 2652b49d
- [一覧](candidate.sha256)54件の一致を再確認。差し戻し後の変更はApp/ReportPage.swiftだけ。独立して読取専用の報告試験13件を両構成で実行し、全件成功。全件実行記録は報告14件が両構成で成功。
- 940・390ptで失敗理由と再試行を表示。4/5件の選択と確認を保持、失敗時に保存・閉鎖・成功表示なし。再試行で同じ内容を受け取り、報告と学習各1件を保存し、シートが閉じて成功表示。通常・低減でエラー試験の3画像ずつを照合し全組一致。M4.5は合格。[通常](failure.log)　[低減](failure-reduced.log)
- SwiftUI画面の進捗を独自計測。通常は両方向3段階の中間値、低減は0。3 SDKのビルドも成功。
- 書き込みを伴うLAN試験は統括の実行結果とコードを独立照合。既存の6件だけを指定しても両構成2件成功、3件失敗、1件はスキップ。診断用一時コピーへの変更は出力追加だけ。待受でEPERMを確認し、データの交換は未検証。試験は不合格。開発用サービスは両方とも独立照会で利用できなかった。[環境確認](access-review.md)

**総合判定は保留**。実機GUI、OSによる動きの低減、実際のiOS、フリック・日本語変換、実通信が残る。独立担当の直接実行、統括の試験ログの照合、端末上の操作は別に扱う。
