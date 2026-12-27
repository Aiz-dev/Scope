# 版別の変更・検収・通常版への反映

[初期試作から Build 30](early.md) → **Scope Lab から FOLD＋LIGHT** · [試験の内訳](tests.md) · [課題と修正](issues.md) · [証拠の索引](evidence.md)

2026年12月、時刻は日本時間。通常版とは当時利用していたアプリを指す。**同じ Build に複数の候補がある。** 英数字8桁は候補の入力一覧の識別子。初期の一覧や検査途中の入力にも識別子を付している。公開用ソースの Git 履歴とは別に追跡する。

## 12月26日　Build 30 から Scope Lab へ

設計案 0.1 の広い用途を 0.2 で開発に絞り、0.3 で文字組みと副操作を調整した。この番号は画面案の版。Architect が既存の保存と手動同期を守る境界、本人の作業と AI 委任の分離、報告の原文・候補・確認手順を整理。Developer は検証用の保存先と認証領域を分離した。Verifier は変更前後の入力、再現記録と実装を照合した。[N01・N02](evidence.md#非公開記録との対応)・[R01](../historical-reports/PLAN-Scope-20261226-1716.md)・[R02](../historical-reports/SPEC.md)

| 工程・候補 | 変更と検収結果 | 次の判断・根拠 |
| --- | --- | --- |
| Phase 0–2　96051ed1 | 通常版30の開発ファイル31点の復元照合。旧形式の読み書き、破損・未知の版・古い更新の拒否を試験 | 既存通信の失敗を含む基準を保存。[R01](../historical-reports/PLAN-Scope-20261226-1716.md) [R03](../historical-reports/RESULTS.md) |
| Phase 3　ecfcea34 → 6bfae62e | ホーム、日課、タスク、メモ。内部試験成功後、別案件の同一ID、日付・窓をまたぐ編集、下書きに指摘。修正し、再起動・再読込と操作処理を再検査 | 検査用の操作は合格。Mac の画面外描画と実機での操作を区別。[R01](../historical-reports/PLAN-Scope-20261226-1716.md) [R03](../historical-reports/RESULTS.md) |
| Phase 4–7　4276d8ac → e51adb73 | 学習の根拠、案件、原文からの報告取り込み、旧形式との往復を統合。レビュー後に報告と関連試験を修正。別プロセスから計画と下書きを復元 | Phase 8–9 は追加71件合格、通信と実機操作を含む総合判定は保留。N02 [R03](../historical-reports/RESULTS.md) |
| モーション　2fb0a78a → 2652b49d | 進捗と画面遷移、動きの低減を検査。容量不足後に検査画面が停止し差し戻し。入力・選択を残して同じ画面で再試行可能にした | 報告再検収合格。Dot は30と候補の全件に合格。Simulator の初回起動では認証領域のエラーが残った。[R04](../historical-reports/Motion-20261226-1815/MOTION.md) [R05](../historical-reports/Motion-20261226-1815/RESULTS.md) [R06](../historical-reports/Motion-20261226-1815/Evidence/independent.md) [R07](../historical-reports/Dot-Verification-20261226-1855/RESULTS.md) |
| 認証　4f7e0070 → 4bc22b48 | 状態の再確認中に入力できる問題等で差し戻し。模擬ストア、専用 Simulator の初回登録・完全終了・再ログインを確認 | 認証範囲で合格。旧21項目はこの時点で4完了・17未完。[R08](../historical-reports/Acceptance-20261226-1859/CHECKS.md) [R09](../historical-reports/Acceptance-20261226-1859/RESULTS.md) [R10](../historical-reports/Acceptance-20261226-1859/independent.md) |
| 操作　4bc22b48 → 1acaa6c9 | 開始・完了・取消、メモ編集と報告の重複防止を確認。選択属性が複数タブにつく問題を修正 | 5条件の再検査合格。修正版の実画面、VoiceOver は未確認。20:23 に通常版移行を承認。[R11](../historical-reports/iOS-Interaction-20261226-2005/independent.md) [R01](../historical-reports/PLAN-Scope-20261226-1716.md) |

## 12月26日　通常版の統合と再構成

| 版・候補 | 変更と検収結果 | 通常版への反映・根拠 |
| --- | --- | --- |
| 0.1 Build 31　b72e0314 | 検証専用の処理を外し、既存の認証・保存・手動同期境界に統合。統合検査8/19 → 19/19。退避時の設定不一致を見逃す検査を修正し8/8。Dot で両構成115件成功 | 導入前の保全確認で停止。配色変更へ。[R12](../historical-reports/Production-20261226-2024/PLAN.md) [R13](../historical-reports/Production-20261226-2024/CHECKS.md) [R14](../historical-reports/Production-20261226-2024/RESULTS.md) [R15](../historical-reports/Production-20261226-2024/independent.md) [R16](../historical-reports/Dot-Production-20261226-2043/RESULTS.md) |
| 0.1 Build 31　1c18638b | 背景・パネル・罫線・トラックの配色を変更。両構成115件合格。20:49 に配色承認 | 20:52 に Mac のみ更新。既存ログイン後のホームを確認。iPhone は30を維持。[R17](../historical-reports/Dot-Production-Dark-20261226/RESULTS.md) [R18](../historical-reports/Dot-Production-OfficialBrand-20261226/RESULTS.md) |
| 0.1 Build 32　e32f5286 → c44d9fbb | カーソル案を採用せず、正式な /Λ をアイコン・起動・左上に反映。先行案のログは Debug 成功までで件数・Release 結果は未確認。正式版は各115件合格 | 21:13 に iPhone、21:15 に Mac。N03 [R18](../historical-reports/Dot-Production-OfficialBrand-20261226/RESULTS.md) |
| 1.0 Build 33　2d507f3d → 6914d63e | R の日課・単発設計から T の ToDo 中心構成へ。個別・全体の削除と復元、旧世代との混在、支援の誤加算、同一単元の重複、中断後の同期を修正。独立再検収後、Dot で各168件合格 | 22:16 の承認後 Mac を更新。iPhone は保全確認まで保留し22:17 更新。初期化の実施はこの更新に含めない。N04 [R19](../historical-reports/Routines-20261226-2119/RESULTS.md) [R20](../historical-reports/Routines-20261226-2119/Evidence/independent.md) [R21](../historical-reports/Routines-20261226-2119/Dot-Acceptance-20261226-2211/RESULTS.md) |

## 12月27日　進捗の巻き戻りと復旧

| 版・候補 | 指摘・修正・再検収 | 通常版への反映・根拠 |
| --- | --- | --- |
| 1.0 Build 34　3533ad2e → acec0766 → 28da5fe8 | 次の具体的な作業と学習履歴の編集を導入。予定日と繰り越し、案件別のID、根拠の独立性を修正。再編集で設定制約を迂回できる問題も再検査。途中の 601c5641 は iPhoneOS の入力一覧のみ | いずれも中間記録。標準ダイアログを使う検査ホストの停止が残った。N04 [R22](../historical-reports/Actions-20261227-0933/RESULTS.md) [R23](../historical-reports/Actions-20261227-0933/Evidence/independent.md) |
| 1.0 Build 34　cdb5fb28 | 対象行で削除を確認し、復元方法を示す形に変更。独立再検収後、Dot の各197件と保存試験に合格。Simulator で完了後に次の作業を追加すると 1/3 → 0/3 に戻った | **差し戻し・未導入**。通常版は33を維持。[R23](../historical-reports/Actions-20261227-0933/Evidence/independent.md) [R24](../historical-reports/Actions-20261227-0933/Dot-Acceptance-20261227-0954/RESULTS.md) |
| 1.0 Build 35　9a1c7e34 → 6cdda08c | 後続は次の学習日に予約。最初の修正では完了した追加行から別の行を編集でき、再度差し戻し。当日の基本行と追加分の操作を分離。Dot 各208件と再起動後の 1/3、2/3、3/3 維持を確認 | 10:33、承認後に33から両端末を更新。10:37 に起動時の欠落と学習案内の指摘。N05 [R25](../historical-reports/Progress-20261227-1002/RESULTS.md) [R26](../historical-reports/Progress-20261227-1002/Evidence/independent.md) [R27](../historical-reports/Progress-20261227-1002/Dot-Acceptance-20261227-1018/RESULTS.md) [R28](../historical-reports/Recovery-20261227-1040/RESULTS.md) |
| 1.0 Build 36　dbfd575a → 76076566 → a4aa6abc | 旧形式で未確認の単元が既習扱いとなる経路を修正。補った作業の順番、進行中の次単元、別の未確認記録で既存成果が隠れる場合を修正。正式アイコンの色・輪郭を検査 | 復旧とアイコンの中間合格。起動の追加要望を統合するため未提出。N06 [R01](../historical-reports/PLAN-Scope-20261226-1716.md) [R29](../historical-reports/Recovery-20261227-1040/Evidence/independent.md) |
| 1.0 Build 36　99e5ac09 | /Λ の約0.8秒の起動を追加。Dot で各221件合格。新規・旧形式の Simulator で初期表示、削除と復元、再認証、識別子の維持を確認 | 11:13、承認後に両端末を更新。比較は初回起動前。実機操作は未確認。N06 [R28](../historical-reports/Recovery-20261227-1040/RESULTS.md) [R29](../historical-reports/Recovery-20261227-1040/Evidence/independent.md) [R30](../historical-reports/Recovery-20261227-1040/Dot-Acceptance-20261227-1108/RESULTS.md) |

## 12月27日　v6.0 Build 36 の起動と FOLD

版番号を 1.0 から 6.0 に変更し、Build は36を維持した。間の版を推測していない。[R31](../historical-reports/Launch-20261227-1428/RESULTS.md) [R33](../historical-reports/Launch-20261227-1428/Dot-Acceptance-20261227-1458/RESULTS.md)

| 候補 | 指摘・修正・再検収 | 通常版への反映・根拠 |
| --- | --- | --- |
| e2ddbcc5 → 8d2f6fe5 → b07ef197 | /Λ の描画を1.2秒、静止とフェードを各0.4秒に延長。Simulator 初回に線上の6点、次の試作で4点が一斉に現れた。次に Mac の停止を模した入力で完成前に終了 | 3候補とも差し戻し。各221件の合格だけで採用していない。N07 [R32](../historical-reports/Launch-20261227-1428/Evidence/independent.md) |
| 4719ba63 | 両 OS で時計を統一し、更新間隔を制限。Simulator と Mac 合成ホストは合格。**実際の Mac では完全終了後、起動634 ms の時点で認証画面となり、表示されなかった** | 15:08 に両端末を更新後、実環境で判定を訂正。N07 [R31](../historical-reports/Launch-20261227-1428/RESULTS.md) [R33](../historical-reports/Launch-20261227-1428/Dot-Acceptance-20261227-1458/RESULTS.md) [R34](../historical-reports/Launch-20261227-1428/Dot-Acceptance-20261227-1458/Mac-live-20261227-1510/RESULTS.md) |
| 1e1b9285 | Mac 初回の背景状態で表示権を消費し、前面になっても再準備しなかった。初期状態とシーン遷移を監視し、表示可能なときに準備。単独で修正・実測し、Dot が別工程で独立 GUI を再検査 | 15:29 に **Mac のみ**更新し、通常版でも描画と認証への遷移を確認。iPhone は 4719ba63。N08 N09 |
| 29624c60 / e5880279 | 正式 FOLD を Mac / iPhone の異なる基準へ適用。各8画像を変更。組み込み確認。起動の /Λ と機能はこの段階で維持 | 15:52 に両端末を更新。実 iPhone のホーム画面目視は未確認。N10 [R01](../historical-reports/PLAN-Scope-20261226-1716.md) |
| 0c0c379e → cbdf8044 | FOLD の折り畳み1秒、光0.4秒、静止0.2秒、フェード0.4秒。アプリ内の印を統一し、開発者の /Λ と区別。初稿の Mac の矩形境界と iOS の白い先行画面を修正。Mac 実 GUI、iPhone Simulator の完全終了後の録画、スキップ、低減、再ロック、認証・復元を範囲別に確認 | 独立検収と Dot の受領検収に合格。16:27 に本人が更新を承認。**16:29 に両端末を cbdf8044 に統一**。N11 N12 [R35](../historical-reports/FOLD-20261227-1559/Evidence/independent.md) [R37](../historical-reports/FOLD-20261227-1559/Dot-Acceptance-20261227-162034/DOT-QA.md) |

Mac 通常版では FOLD の折り畳み、完成、光、認証画面を確認。実 iPhone は導入と導入前後の保存内容一致まで。認証と保存・再起動復元の操作確認には専用 Simulator を使用した。確認範囲の違いは[未確認の一覧](README.md#現行版で未確認の範囲)を参照。
