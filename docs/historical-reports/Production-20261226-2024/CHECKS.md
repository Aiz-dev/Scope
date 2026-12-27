> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 前回からの21項目　12月26日20時台の再判定

[19時台の一覧](../Acceptance-20261226-1859/RESULTS.md)を履歴として保存。元の21件中4件完了、17件未完。部分合格を完了に含めない。別枠の通常版準備は[結果](RESULTS.md)と[独立判定](independent.md)を参照。機能の確認と実機配布を区別する。

|番号|判定|根拠と残り|
|---|---|---|
|0.9|合格|[DotのBuild 30 Debug 44/44](../Dot-Verification-20261226-1855/baseline-debug-full.log)|
|0.10|合格|[DotのBuild 30 Release 44/44](../Dot-Verification-20261226-1855/baseline-release-full.log)|
|1.12|未完|確定仕様の移行は本人承認済み。[画面](../Motion-20261226-1815/Review.html)以外で未確定だった意匠の個別評価は記録なし|
|3.23|部分合格|[2/5→開始→3/5→取消2/5、メモ、報告](../iOS-Interaction-20261226-2005/Simulator.md)。操作後の再起動・翌日・実機の一連の検収が残る|
|7.6|未測定|[Mac→iPhone](Evidence/devices-end.log)。実端末を認識できず|
|7.7|未測定|[iPhone→Mac](Evidence/iphoneos-signed.log)。実機配布不可|
|7.8|未測定|[Mac内の通信](../Dot-Verification-20261226-1855/RESULTS.md)は合格。実機再同期時の差分ゼロは未検証|
|8.0a|合格|[旧Labの両構成115/115](../Acceptance-20261226-1859/dot-verified.json)。別枠の[Build 31](Evidence/parity.json)は両構成とも全件合格に届かず|
|8.0b|部分合格|[通常版のSimulator署名](Evidence/iphonesimulator-signed.log)、[iOSコンパイル](Evidence/iphoneos-compile.log)、[Macコンパイル](Evidence/macosx-compile.log)は成功。実機署名・画面未完|
|8.2|部分合格|[17eでの初回設定・再ログイン](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-auth.md)と操作。小画面が残る|
|8.3|部分合格|[Macの描画](../Motion-20261226-1815/Screens/Mac.png)と[iOSのホーム](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-home-relogin.png)は別段階。実機でのv3照合が残る|
|8.5|部分合格|[低減オン・標準文字拡大と復旧](../iOS-Interaction-20261226-2005/Simulator.md)と[選択属性修正](Evidence/traits.log)。修正後の実画面、VoiceOver、端末での動きは未確認|
|8.6|未測定|[Mac画面取得の制約](../Acceptance-20261226-1859/screen-diagnosis.txt)。物理キー操作が残る|
|8.7|部分確認|[iOSかなキー、候補、途中挿入](../iOS-Interaction-20261226-2005/Simulator.md)。実機フリックが残る|
|8.8|部分合格|[変換中の閉じ直し・挿入・保存・再表示](../iOS-Interaction-20261226-2005/Simulator.md)。MacとiPhoneの実機が残る|
|8.9|未測定|[端末の制約](Evidence/devices-end.log)。実機間のQRと手動Wi-Fi同期未確認|
|9.4|部分提出|[表示資料](../Motion-20261226-1815/Review.html)と[認証後のホーム](../Dot-Verification-20261226-1855/iOS-Simulator-4bc22b48-home-initial.png)。通常版実機の画面未提出|
|9.5|部分合格|[Mac事前退避](Evidence/backup.log)、[別フォルダへの復元](Evidence/restore-rehearsal.log)、[データ往復](Evidence/compatibility.log)合格。両端末停止時の退避・実機復帰が残る|
|9.6|承認済み|[本人が通常版移行を明示承認](../PLAN-Scope-20261226-1716.md)。再承認不要|
|9.7|反映前|[通常版の固定候補](production.sha256)と[原本の一致](Evidence/original-final.log)。[通常版への書込み不可](Evidence/preflight-end.log)|
|9.8|反映前|[手順](RESTORE.md)を準備。更新後の認証・保存・再起動・同期は実機作業として残る|
