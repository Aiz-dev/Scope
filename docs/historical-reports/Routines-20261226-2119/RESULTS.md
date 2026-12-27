> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope 1.0（Build 33）　ToDo中心の移行候補

2026年12月26日 JST　**候補 6914d63e。機能の独立再検収は合格。通常版への導入は保留。**

現行のBuild 32、実データ、認証、接続端末、Codexの学習プロジェクトは変更していない。初期化・削除・復元を行ったのは隔離した架空データのみ。インストールも自動初期化も行っていない。

[Dot向け手順と復元条件](DOT.md)　[提出ソース](Scope-1.0-33-6914d63e-source.tar.gz)　[配布物の照合](Evidence/package.log)　[独立Verifierの判定](Evidence/independent.md)　[既存PLAN](../PLAN-Scope-20261226-1716.md)

## 操作と変更点

- ホームに「今日のタスク」を置き、ルーティンと単発の完了数、次の行動、開始済みの続き、完了と取消を分けた。単発は案件・期限なしでも追加・編集できる。既存のタスクモデルと日別完了履歴を使う。
- ルーティンはTS体系学習30分、01-ToDo実践開発40分、復習・学習記録20分。12月27日開始、週6日。休養日は変更可能な土曜を初期値とし、2027年1月4日〜10日は両端を含め休養。旅行は単日・期間で追加できる。日課の未完了分は繰り越さず、完了は単元の習熟度に影響しない。
- 学習・開発から「今日のタスクに追加」を1回押す。途中の作業は翌日も同じタスクとして継続できる。再追加時の重複を防ぐ。学習計画、単元記録、報告取り込みは全10章・必修30・発展4に対応。単元IDと章の矛盾は保存前に拒否する。
- 案件の設定から「プロジェクトを削除」。管理情報の退避・再読込を先に行い、メモ、ログ、日報、添付、報告原文は残す。過去名・別名が履歴から案件や新たな作業として戻ることを防ぐ。
- 「開発 → 管理データと復元」で初期化の対象と件数を見て、確認語を入力した場合にだけ再構成。直前の状態を操作別に保全。復元も同画面から行う。保存先の破損や古い表示のままの上書きは停止する。

| 初期化後の管理案件 | 次の作業 |
|---|---|
| TS 体系学習 with Codex | U01 誰が型を調べ、誰が実行するか（第1回） |
| 体系開発実践学習01 &#124; ToDo | 現在地と次の実装をCodexで確認。進捗・期限は未設定 |
| Agentic Coding | 未設定 |

初期化後の34単元はすべて未履修。新規の単発は0件。既存の手動同期範囲を維持。案件計画に採用したタスク名は同期対象。個人の日課・案件なしの単発・学習概要・担当や活動などの追加項目・報告原文・下書きは端末内に保持する。合意済みの学習概要と担当・活動・予定の共有拡張は将来の変更として分離している。削除と初期化は端末単位。旧計画と世代が違う場合は計画の転送を保留する。

## 画面

実装したSwiftUIのホームをmacOS上で架空データから直接描画した。通常日は日課1/3、単発0/3、休養日は単発のみ。iPhone幅は390 pt。ナビゲーション、実際のタップ、端末のログイン、アニメーションの実測は含まない。

| 幅 | 12月27日 | 1月4日 |
|---|---|---|
| Mac 1160 pt | [通常日](Screens/Mac-routine.png) | [休養日](Screens/Mac-rest.png) |
| iPhone 390 pt | [通常日](Screens/iPhone-width-routine.png) | [休養日](Screens/iPhone-width-rest.png) |

[描画条件と4枚の照合値](Evidence/preview-20261226-220348-76033.log)

## 検証結果

| 対象 | Debug | Release |
|---|---|---|
| Build 33　全件 | [164成功・3失敗・1スキップ](Evidence/independent-debug-full.log) | [164成功・3失敗・1スキップ](Evidence/independent-release-full.log) |
| Build 33　既存LAN6件を除外した再試験 | [162/162](Evidence/independent-debug-nonlan.log) | [162/162](Evidence/independent-release-nonlan.log) |
| 同じ環境のBuild 32　全件 | [111成功・3失敗・1スキップ](Evidence/base32-debug-full.log) | [111成功・3失敗・1スキップ](Evidence/base32-release-full.log) |
| 追加のメモリ上の通信シナリオ | [4/4](Evidence/supplement-debug.log) | [4/4](Evidence/supplement-release.log) |

両構成の既存LAN試験で日報、メモ、計画の3件に `CancellationError()`。TCPループバックは待受権限不足で1件スキップ。同環境のBuild 32でも同じ結果。追加の4件は [別の検査](Validation/memory-exchange.py) で既存の判定103行を保ち、TCPを使わず要求・応答と保存を確認。実際の通信の合否は未確定で、追加試験を全件の合格数に足していない。

| ビルド | 構成 | 確認した範囲 |
|---|---|---|
| [Mac](Evidence/build-macosx.log) | Release | ビルド成功、未署名 |
| [iPhone向け](Evidence/build-iphoneos.log) | Debug | ビルド成功、未署名 |
| [iOS Simulator](Evidence/build-iphonesimulator.log) | Debug | ビルド成功、ローカル署名確認、未起動 |

- [原本4点のハッシュ](Evidence/inputs.sha256)・[34単元の照合](Evidence/learning-v1-inputs.log)・[最終集計](Evidence/audit.log)。管理の保全と復元15件、管理同期8件、日課・単発10件、今日への反映5件を含む。
- [Build 32の原本53件](build32.sha256) は照合時点で一致。[最終候補63件](production.sha256) のうち追加10件・変更14件。[全差分](Evidence/build32-to-33.diff)。既存のロゴ・画像、主要配色、認証、モーション、ノートと下書きの処理を照合した。動きの低減はコードで維持し、端末での動作確認を残す。
- [試験の実行方法](Validation/verify-all.sh)・[ビルド方法](Validation/build.sh)・[監査](Validation/audit.py)。検証用スクリプトは作業場所で使用済み。Dotは [移行前検査](DOT.md) の `Recheck.py` を使用する。
- 配布物は63ファイル、照合表、検査用スクリプトの計65ファイル。展開後の全バイト一致、検査用に1ファイルだけ改変したコピーの拒否を確認。テスト用の生成データ、アプリの実データ、鍵、端末バックアップ、署名済みバイナリを含めていない。

**残件**　Dotの許可環境で全件再試験と正式署名、隔離したMac・実iPhoneで認証、操作、保存、再起動、日付境界、実通信を確認する。今回の本人承認前に通常版への導入と実データの初期化を行わない。
