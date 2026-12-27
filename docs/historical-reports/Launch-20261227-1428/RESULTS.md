> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope 6.0 · Build 36　起動ロゴの検収結果

2026年12月27日 JST　**隔離版 4719ba63 は独立検収に合格。通常版は未更新。**

[画面を並べて再生](Review.html)　[独立検収の記録](Evidence/independent.md)　[Dot向け手順](DOT.md)　[差分](launch.patch)

描画1.2秒、完成後の静止0.4秒、背景とロゴのフェード0.4秒を、MacとiPhoneの共通処理で制御します。最初の描画準備や長時間の停止で線が飛ばないように、1回の更新で進む時間を最大1/24秒に制限しました。起動準備や低フレームレートが続く場合は実時間が延びます。タップ、背景移行、エラーの優先は維持します。

## 画面で確認したこと

| 検査 | 結果 |
|---|---|
| [Macの初回](Launch-Mac.png) | 認証準備の開始から1,236msに旧版と同一の完成像。1,603msまで一致し、2,038msに認証画面と一致。元の72枚とAPNGを全画素照合 |
| [Macの各条件](Evidence/mac-check.log) | 合成ホスト191枚。再起動、初回設定、エラー、同一セッション、低減、長い停止を検査。描画・静止・フェードの各段階でクリック後にスキップし、再ロックで再生なし |
| [Macで1.105秒停止](Evidence/mac.log) | 認証準備から2,107ms時点で描画を継続。2,357〜2,691msに完成形を観測し、フェード後3,108msに認証画面。ビルド並行時の[操作時刻超過による中止](Evidence/mac-load-incomplete.log)を残し、同じ判定で単独再実行 |
| [iPhone初回](Screens/iPhone-first.mov)・[再起動](Screens/iPhone-restart.mov) | 専用iPhone 17eシミュレータの全231枚・203枚。左斜線からΛの右脚まで順に出現。完成色の面積がピークの99.9%以上の区間は各440ms。警告色が現れたのはフェード中。[元映像の測定値](Evidence/phone-check.log) |
| [iPhoneタップ](Evidence/tap.log) | XCUITest 1件合格。[操作前](Screens/iPhone-BeforeTap.png)・[操作後](Screens/iPhone-AfterTap.png)・[期限後](Screens/iPhone-AfterDeadline.png)を照合。入力欄2つ、キーボードなし、再生なし。短縮時間の値は未確定 |
| [低減時](Evidence/reduced.log) | Macは完成像から136ms時点に認証表示。iPhoneではSwiftUI環境値を専用コピーの入口に注入し、ロゴ上の6点が同時に出現、143ms後に認証表示。OS設定は変更していない |

## 回帰と範囲

[PostCore全試験](Evidence/regression.log) は [Debug](Evidence/debug.log) と [Release](Evidence/release.log) で同じ221件を各1回実行。各221合格、失敗0、スキップ0。候補の再試行、画面検査、部分試験は加算していません。[Mac](Evidence/macosx.log)・[iPhoneOS](Evidence/iphoneos.log)・[Simulator](Evidence/iphonesimulator.log) はarm64ビルド成功。いずれも6.0 Build 36です。互換用の旧形式の onChange などに非推奨警告があります。

[68ファイルの照合](Evidence/freeze.log) では通常版のソースが基準と一致し、候補の差分は2ファイルだけです。[ソースの展開と逆向きの差分適用](Evidence/package.log) で基準68件を復元できました。ログ中のNextは検査時の一時フォルダ名で、同一ハッシュの候補をこのフォルダへ移しています。

Macは認証・保管を置き換えたSwiftUIホスト、iPhoneは専用シミュレータの検査です。実機iPhone、正式署名、実認証、通常版への導入と本人の最終評価は未確認です。
