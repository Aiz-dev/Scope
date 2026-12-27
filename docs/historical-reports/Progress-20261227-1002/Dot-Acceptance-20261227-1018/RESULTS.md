> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Dot独立再検収｜Scope 1.0 Build 35（6cdda08c）
2026-12-27 10:18〜10:23 JST

**差し戻し項目は解消。独立自動試験、正式署名、専用iOS Simulatorでの主要操作は合格。通常版への移行は人間の承認とバックアップ確認待ち。物理端末の実操作・双方向Wi-Fi・モーション体感は未確認。**

| 検収項目 | 結果 |
|---|---|
| 配布ハッシュ、手順/証拠一覧、ソース67件、Simulator ZIPのSHA-256と署名 | 合格 |
| Debug/Release全208件 | 各208/208、計416/416（失敗・スキップ0）。各LAN6、管理同期8、日次11、行動14、学習履歴15 |
| 正式署名済みMac Release / iPhone Debug | 合格。正式ID・Team・1.0(35)一致。プロファイルは2026/12/31 18:22 JSTまで、接続中iPhoneに適合 |
| iOS専用検査版の初期認証・完全終了・再認証 | 合格。専用Simulatorと独立ID、検査用の一時値だけを使用 |
| 中断してそのまま終了・再ログイン | 合格、0/3・体系学習取り組み中、元IDのまま |
| 体系学習終了→後続「書いて」登録 | 合格、1/3のまま、次は実践、12/28の予約を保持。実iOSキーボード・日本語変換で操作 |
| 完全終了・再ログイン・後続再保存 | 合格、1/3、同じ「書いて」。同一予約・重複なし |
| 実践終了→後続保存 | 合格、2/3のまま、次は復習 |
| 復習終了→後続保存 | 合格、3/3・当日完了 |
| 学習中のU01登録、削除キャンセル、削除、復元 | 合格。復元は同一ID、U01学習中のまま、履修・自力到達など未確認を保持。ToDo3/3の後も単元習熟を勝手に加算しない |
| 3段階の保存ファイル照合 | 合格、今日完了3・翌日の予約3、全6ID一意、休養1/4〜10。Logs/simulator-state-assertions.log |
| 休養明け、追加学習の別枠・誤編集防止 | 今回自動テストにて合格。翌日の実時間観測・iOS追加学習の実操作は未確認 |
| 通常版保全 | 原本63ファイルの前後ハッシュ一致。現用Mac/iPhoneのアプリ、実データ、認証、設定へ書き込みなし |

### 証跡
- Logs/debug.log、Logs/release.log
- Logs/macosx.log、Logs/iphoneos.log、signed.sha256
- Screens/00-start.png、Screens/01-theory-saved.png、Screens/03-all-saved.png
- Logs/simulator-state-assertions.log（専用Simulator架空記録のみ）
- Logs/production-before.log、Logs/production-after.log

正式署名アプリは Signed/Mac と Signed/iPhone に保存。通常版への導入は本人がこの版の移行を明示承認し、Build33のMacおよびiPhone各データを別個にバックアップ、復元経路を確認してから。今回、データ初期化を行わない。実機上で既存認証・データ保持・起動・手動同期を検収する。
