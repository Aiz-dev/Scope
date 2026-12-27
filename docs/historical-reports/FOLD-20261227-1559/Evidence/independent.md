> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope FOLD 独立検収記録

2026年12月27日　対象 cbdf8044。判定担当 [agent role]。統括が受け取った読み取り検収の要旨。総合 **PASS**。通常版更新と本人承認は含まない。

- ソース72点を照合。変更4点の差分を逆適用してMac基準のハッシュに一致。iPhone基準との違いは元からあるMacの初回表示制御。ScopeLock、保存、初回表示、セッション、タップ、AppIconに変更なし。PNGは正式素材と一致。表示204pt、ロゴ最遠端は中心から約90.75pt。外周の処理が始まる92pt以内に収まる。
- Macの独立ReleaseアプリはPID 50285→50355、Simulatorは49679→49812。終了と別プロセスでの再起動、静止画、動画、時刻と各面の明度を照合。下から上に光が伝わる。上面のピークは下よりMacで52ms・55ms、iPhoneで66ms・50ms遅い。完成後に静止してからフェードし、認証は途中で出ない。
- Macは126・122枚、iPhoneは178・196枚の表示フレームを復号。iPhone再起動のコンテナ197標本に対し復号196枚。差は演出前の暗背景1.030秒。演出区間の表示時刻に欠落なし。
- Mac追加10本とSimulatorの低減録画を照合。4区間のクリック、低減時の完成像、再ロックと新規窓で再生なし。Macは空の画面枠の大小、iPhoneはホームと復元後の実画面でFOLDを確認。専用Simulatorで認証、メモ保存と再起動復元が成功。タップ初回はXCTest成功後の追加確認で撮影間隔1229msが上限超過。同じテストを再実行して550ms、直後と期限後の認証画像は一致。
- 同じ221テストのDebug・Release、時計142条件と状態27条件を確認。両ZIPのCRC、専用ID、6.0/36、Mac実行ファイル39f6f0caと録画対象、SimulatorのFOLDGround設定を確認。受領はPNGを含むWorkspaceで行う。

統括が追加した参考測定は [wall.log](wall.log) と [receipt.log](receipt.log)。別ビルド完了後の同一実行ファイルでの再測定。独立検収後のアプリ変更なし。
