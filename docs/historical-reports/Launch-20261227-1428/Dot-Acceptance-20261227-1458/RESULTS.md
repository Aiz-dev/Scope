> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Dot 独立受領検収｜Scope 起動ロゴ改良
2026-12-27 15:03 JST。候補 4719ba634ad3c92f9c7bfc7e887da16a0c247fc80135be878bee3de9fae337d5。通常版 1.0 Build 36 は未変更。

## 結果
- handoff 617件・package 2件・候補68ファイルをSHA-256照合。基準99e5ac09との差分はScopeView.swiftとproject.pbxprojの2ファイル。後者はMARKETING_VERSION 1.0→6.0の2箇所。Build 36維持。
- 独立再実行：Debug 221/221、Release 221/221。失敗・スキップなし。442は2構成の実行数。タイミング検査失敗0。
- 専用iPhone 17e Simulator、初回/再起動ともに独立録画・復号。初回222フレーム、再起動199フレーム。完成ロゴ静止439ms/440ms、順序どおり描画、フェード、認証表示前の打ち切りなし。ピクセル測定で確認。実認証・入力なし。検査端末のみ削除。
- Mac：高負荷下の独立合成ホストでは時刻制限により最初の操作試験中止。描画が負荷に応じて延びる結果は保持。元の提出動画・画像・測定ログは再照合し基準合格。Simulator停止後、描画中・静止中・フェード中のマウススキップ3件、再ロック後再生なし3件を再実行し全て合格。ログに中止と再試行を分けて保存。
- 通常版原本68件は前後完全一致。通常版アプリ・実データの変更なし。正式署名・物理iPhoneでの操作、本人の版番号選択・移行承認は未確認。通常版への反映は別工程。
