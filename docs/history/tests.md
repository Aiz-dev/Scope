# テストと再検収の記録

[履歴の入口](README.md) · [初期試作〜通常版30の試験](early.md#試験の内容) · [テスト名と定義221件](test-cases.md) · [版別検収](releases.md) · [課題と修正](issues.md)

## 件数の読み方

- 表は **合格 / 失敗 / スキップ** の順。各行の「全件」は一つの構成のテスト数。時刻は2026年の日本時間。Debug と Release は同じ検査項目を別々に実行した。全期間の累計は作らない。
- 「各」は両構成それぞれ。「—」はこの表でその実行を確認・採用していない欄。実施ゼロとも成功とも判定しない。Dot は制作側とは別に候補を受領して検査した工程。
- [N13 のログ](evidence.md#非公開記録との対応)でクラス名・メソッド名ごとの終了結果を照合。開始行、スイートの集計行、同じログの複製は数えない。複数の検査式が同じテストで失敗しても失敗したテストは1件。ログの途中に警告が割り込んだ行は開始行と終了行、スイート合計を照合した。
- 基準44件から Lab で71件増えて115件。続く全体試験の規模は33で168件、34で197件、35で208件、36で221件。修正途中の試験や名称変更は純増数に足さない。画面録画・時計・署名や保全の検査は別の判定。

## 12月26日　基準・Lab・Build 31〜33

| 版・候補と検査段階 | 全件 | Debug | Release | LAN 6件を外した別実行 | 根拠 |
| --- | ---: | --- | --- | --- | --- |
| 30 基準・制作 17:19〜17:20 | 44 | 40 / 3 / 1 | 40 / 3 / 1 | — | [R03](../historical-reports/RESULTS.md) |
| Lab 負荷試験時 17:53 | 114 | 109 / 4 / 1 | 未確認 | — | N13 |
| Lab e51adb73 | 115 | 111 / 3 / 1 | 111 / 3 / 1 | — | [R03](../historical-reports/RESULTS.md) |
| 30 基準再試行 18:17〜18:18 | 44 | 40 / 3 / 1 | 40 / 3 / 1 | — | N13 |
| モーション初回 18:23〜18:24 | 115 | 111 / 3 / 1 | 111 / 3 / 1 | — | [R01](../historical-reports/PLAN-Scope-20261226-1716.md) [R06](../historical-reports/Motion-20261226-1815/Evidence/independent.md) |
| 2fb0a78a 18:31 | 115 | 111 / 3 / 1 | 111 / 3 / 1 | — | [R01](../historical-reports/PLAN-Scope-20261226-1716.md) [R06](../historical-reports/Motion-20261226-1815/Evidence/independent.md) |
| 2652b49d・制作 | 115 | 111 / 3 / 1 | 111 / 3 / 1 | — | [R05](../historical-reports/Motion-20261226-1815/RESULTS.md) |
| 30 同じ基準・Dot | 44 | 44 / 0 / 0 | 44 / 0 / 0 | — | [R07](../historical-reports/Dot-Verification-20261226-1855/RESULTS.md) |
| 2652b49d・Dot | 115 | 115 / 0 / 0 | 115 / 0 / 0 | — | [R07](../historical-reports/Dot-Verification-20261226-1855/RESULTS.md) |
| 認証途中版 19:10・制作 | 115 | 111 / 3 / 1 | 111 / 3 / 1 | — | [R09](../historical-reports/Acceptance-20261226-1859/RESULTS.md) |
| 31 b72e0314・制作 | 115 | 111 / 3 / 1 | 111 / 3 / 1 | 各109 / 0 / 0 | [R14](../historical-reports/Production-20261226-2024/RESULTS.md) |
| 31 b72e0314・Dot | 115 | 115 / 0 / 0 | 115 / 0 / 0 | — | [R16](../historical-reports/Dot-Production-20261226-2043/RESULTS.md) |
| 31 1c18638b・Dot | 115 | 115 / 0 / 0 | 115 / 0 / 0 | — | [R17](../historical-reports/Dot-Production-Dark-20261226/RESULTS.md) |
| 32 c44d9fbb・Dot | 115 | 115 / 0 / 0 | 115 / 0 / 0 | — | [R18](../historical-reports/Dot-Production-OfficialBrand-20261226/RESULTS.md) |
| 32 再試行 21:21 | 115 | 111 / 3 / 1 | 集計なし | — | N13 |
| 32 同じ基準・33の制作環境 | 115 | 111 / 3 / 1 | 111 / 3 / 1 | — | [R19](../historical-reports/Routines-20261226-2119/RESULTS.md) |
| 33 2d507f3d・差し戻し | 164 | 160 / 3 / 1 | 160 / 3 / 1 | 各158 / 0 / 0 | [R20](../historical-reports/Routines-20261226-2119/Evidence/independent.md) |
| 33 6914d63e・制作 | 168 | 164 / 3 / 1 | 164 / 3 / 1 | 各162 / 0 / 0 | [R19](../historical-reports/Routines-20261226-2119/RESULTS.md) |
| 33 6914d63e・Dot | 168 | 168 / 0 / 0 | 168 / 0 / 0 | — | [R21](../historical-reports/Routines-20261226-2119/Dot-Acceptance-20261226-2211/RESULTS.md) |

**Lab の負荷試験**　大きな待ち行列の試験（[No.076](test-cases.md#保存の整合性と再読み込み)）で3つの検査式が失敗。LAN 3件を含む6 failures は、失敗したメソッド4件に対応する。この試験は最終候補で合格した。

基準の Release は通常のビルドがデバッグシンボル生成で止まり、生成済みの XCTest を直接実行した値。モーション初回の全件ログと、候補 `2fb0a78a` で独立実行した39件は別の範囲。19:10 の実行は修正途中の PostCore で、認証修正版の画面操作を保証しない。32 の21:21の Release ログはビルドの途中まで。後続の両構成の結果とは区別した。[R03](../historical-reports/RESULTS.md)・[R06](../historical-reports/Motion-20261226-1815/Evidence/independent.md)・[R09](../historical-reports/Acceptance-20261226-1859/RESULTS.md)

## 12月27日　Build 34〜36

| 版・候補と検査段階 | 全件 | Debug | Release | LAN 6件を外した別実行 | 根拠 |
| --- | ---: | --- | --- | --- | --- |
| 34 3533ad2e・初稿 | 186 | 180 / 5 / 1 | 180 / 5 / 1 | 各178 / 2 / 0 | [R23](../historical-reports/Actions-20261227-0933/Evidence/independent.md) |
| 34 acec0766・再検 | 196 | 192 / 3 / 1 | 192 / 3 / 1 | 各190 / 0 / 0 | [R23](../historical-reports/Actions-20261227-0933/Evidence/independent.md) |
| 34 28da5fe8・確認画面 | 197 | 193 / 3 / 1 | 193 / 3 / 1 | 各191 / 0 / 0 | [R23](../historical-reports/Actions-20261227-0933/Evidence/independent.md) |
| 34 cdb5fb28・制作 | 197 | 193 / 3 / 1 | 193 / 3 / 1 | 各191 / 0 / 0 | [R22](../historical-reports/Actions-20261227-0933/RESULTS.md) |
| 34 cdb5fb28・Dot | 197 | 197 / 0 / 0 | 197 / 0 / 0 | — | [R24](../historical-reports/Actions-20261227-0933/Dot-Acceptance-20261227-0954/RESULTS.md) |
| 35 9a1c7e34・初稿 | 207 | 203 / 3 / 1 | 203 / 3 / 1 | 各201 / 0 / 0 | [R26](../historical-reports/Progress-20261227-1002/Evidence/independent.md) |
| 35 6cdda08c・制作 | 208 | 204 / 3 / 1 | 204 / 3 / 1 | 各202 / 0 / 0 | [R25](../historical-reports/Progress-20261227-1002/RESULTS.md) |
| 35 6cdda08c・Dot | 208 | 208 / 0 / 0 | 208 / 0 / 0 | — | [R27](../historical-reports/Progress-20261227-1002/Dot-Acceptance-20261227-1018/RESULTS.md) |
| 36 dbfd575a・復旧初稿 | 219 | 215 / 3 / 1 | 215 / 3 / 1 | 各213 / 0 / 0 | N06 |
| 36 76076566・一覧修正 | 219 | 215 / 3 / 1 | 215 / 3 / 1 | 各213 / 0 / 0 | N06 |
| 36 a4aa6abc・中間検収 | 221 | 217 / 3 / 1 | 217 / 3 / 1 | 各215 / 0 / 0 | [R01](../historical-reports/PLAN-Scope-20261226-1716.md) N06 |
| 36 99e5ac09・起動統合 | 221 | 217 / 3 / 1 | 217 / 3 / 1 | 各215 / 0 / 0 | [R28](../historical-reports/Recovery-20261227-1040/RESULTS.md) |
| 36 99e5ac09・Dot | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R30](../historical-reports/Recovery-20261227-1040/Dot-Acceptance-20261227-1108/RESULTS.md) |
| 6.0 e2ddbcc5・差し戻し | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R32](../historical-reports/Launch-20261227-1428/Evidence/independent.md) N07 |
| 6.0 8d2f6fe5・差し戻し | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R32](../historical-reports/Launch-20261227-1428/Evidence/independent.md) N07 |
| 6.0 b07ef197・差し戻し | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R32](../historical-reports/Launch-20261227-1428/Evidence/independent.md) N07 |
| 6.0 4719ba63・制作 | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R31](../historical-reports/Launch-20261227-1428/RESULTS.md) |
| 6.0 4719ba63・Dot | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R33](../historical-reports/Launch-20261227-1428/Dot-Acceptance-20261227-1458/RESULTS.md) |
| 6.0 1e1b9285・Mac 修正 | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | N08 N09 |
| 6.0 cbdf8044・制作 | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R35](../historical-reports/FOLD-20261227-1559/Evidence/independent.md) |
| 6.0 cbdf8044・Dot | 221 | 221 / 0 / 0 | 221 / 0 / 0 | — | [R37](../historical-reports/FOLD-20261227-1559/Dot-Acceptance-20261227-162034/DOT-QA.md) |

**34 初稿の失敗数**　XCTest の集計は各6 failures。うち3つの予定日不一致は `TodayTests` の2メソッド（`testAddEditOrderAndOneOffCompletionAcrossDates` と `testSameStepIDInDifferentPlansRetainsBothActionsWithIndependentCompletion`）で発生した。LAN 3件と合わせて失敗したメソッドは5件。LAN 除外後も2件失敗し、後続候補で解消した。最終候補は Dot で全件合格後、別の操作検査で差し戻された。[R23](../historical-reports/Actions-20261227-0933/Evidence/independent.md)・[R24](../historical-reports/Actions-20261227-0933/Dot-Acceptance-20261227-0954/RESULTS.md)

**36 の実行単位**　6.0 の全行は Build 36。Mac 修正の Dot は制作側の実行ログを照合。画像だけの FOLD アイコン更新では新しいコード試験を計上しない。FOLD＋LIGHT では Dot の Core 実行を掲載し、受領物や Simulator 一式に付属したログの控えは加算していない。[公開用ソースの試験](../PUBLIC-EXPORT-TESTS.md)も同名221件を Debug・Release で各221合格、失敗・スキップ各0。公開用ソースの macOS Release、iOS Simulator Debug ビルドも成功。

## 通信と再実行

待受が制限された環境では `LANSyncTests` の6件が各2合格・3失敗・1スキップ。下記の4件を含め、Dot が待受できる環境で再実行した基準と各受領候補の結果は上表に分けて示した。失敗した実行を後の合格で置き換えていない。[R06](../historical-reports/Motion-20261226-1815/Evidence/independent.md)・[R07](../historical-reports/Dot-Verification-20261226-1855/RESULTS.md)・[R10](../historical-reports/Acceptance-20261226-1859/independent.md)・[R14](../historical-reports/Production-20261226-2024/RESULTS.md)・[R19](../historical-reports/Routines-20261226-2119/RESULTS.md)

| メソッド | 待受制限下の結果 |
| --- | --- |
| testDaySyncRetryUpdateAndConflict | 日報の再送・競合で失敗 |
| testManualMemoSyncCopiesBothDirectionsOnceAndKeepsOtherDataLocal | メモの双方向転送で失敗 |
| testPlansPinsRenameConflictAndLaunch | 計画・改名・競合で失敗 |
| testTCPOnLoopback | 待受権限不足でスキップ |

3件の例外は `CancellationError`。診断ログに待受拒否があり、同条件の変更前にも発生した。Mac 内のループバック試験と、メモリ上で要求・応答を確認した補助試験には実機間の通信を含めない。33〜36 の補助4件や管理同期8件、LAN 6件の単独再試行を全件数に加えていない。

## 全件数に加えない主な試験

| 段階 | 条件と結果 | 根拠 |
| --- | --- | --- |
| Lab の試作 | 旧形式の互換性8件、保存保護2件。Phase 3 の55件は成功したが操作・データの指摘あり。修正後の LAN 除外79件成功。別プロセスでの下書き復元、旧版往復、検索10条件も確認 | [R01](../historical-reports/PLAN-Scope-20261226-1716.md) [R03](../historical-reports/RESULTS.md) |
| 操作とモーション | 独立検査は初回各39件、報告の再検査は各13件で合格。通常と低減、容量不足・再試行、確認前の保存禁止を確認。報告全14件の内訳と区別 | [R05](../historical-reports/Motion-20261226-1815/RESULTS.md) [R06](../historical-reports/Motion-20261226-1815/Evidence/independent.md) |
| 認証・選択状態 | 模擬ストア7件合格。Simulator で再ログイン。タブの選択属性は旧版5件中4件失敗、修正後5件合格。VoiceOver の実操作は未確認 | [R10](../historical-reports/Acceptance-20261226-1859/independent.md) [R11](../historical-reports/iOS-Interaction-20261226-2005/independent.md) |
| 31 統合 | 統合8/19 → 19/19、退避異常の検出8/8、選択状態5/5。記録を使った判定処理の13件は別。認証の模擬試験と実機の既存アカウントを分ける | [R14](../historical-reports/Production-20261226-2024/RESULTS.md) [R15](../historical-reports/Production-20261226-2024/independent.md) |
| 33 管理 | 管理の保全・復元15件、管理同期8件、日課・単発10件、今日への反映5件。復旧不能時の同期、単元名重複の指摘を修正して再検収 | [R19](../historical-reports/Routines-20261226-2119/RESULTS.md) [R20](../historical-reports/Routines-20261226-2119/Evidence/independent.md) |
| 34〜36 回帰 | 34 は行動14・学習履歴15、35 は日次11、36 は復旧13がそれぞれ最終候補で合格。Simulator の新規・旧形式、削除・復元・再認証も別に実測 | [R24](../historical-reports/Actions-20261227-0933/Dot-Acceptance-20261227-0954/RESULTS.md) [R27](../historical-reports/Progress-20261227-1002/Dot-Acceptance-20261227-1018/RESULTS.md) [R30](../historical-reports/Recovery-20261227-1040/Dot-Acceptance-20261227-1108/RESULTS.md) |
| 6.0 の描画 | 通常・低減各40,001点、72状態、割り込み128条件、停止等40系列。高負荷で Mac 操作試験が一度中止、再実行成功。合成ホストでは通常 Mac の非表示を捕捉できず | [R32](../historical-reports/Launch-20261227-1428/Evidence/independent.md) [R33](../historical-reports/Launch-20261227-1428/Dot-Acceptance-20261227-1458/RESULTS.md) [R34](../historical-reports/Launch-20261227-1428/Dot-Acceptance-20261227-1458/Mac-live-20261227-1510/RESULTS.md) |
| Mac 修正 | 状態27条件中8失敗から全合格。修正前2回で非表示、修正後は計測・Release・展開後の各2回で表示。Dot も別途2回起動し、更新後の通常版を確認 | N08 N09 |
| FOLD＋LIGHT | 時計142条件中17不一致から全合格、状態27条件合格。両 OS の初回と再起動を録画。タップ後の追加撮影が初回1,229 msで上限超過、再試行550 ms、Dot 591 ms。応答時間と撮影間隔を区別 | [R01](../historical-reports/PLAN-Scope-20261226-1716.md) [R35](../historical-reports/FOLD-20261227-1559/Evidence/independent.md) [R37](../historical-reports/FOLD-20261227-1559/Dot-Acceptance-20261227-162034/DOT-QA.md) |

初期版の実機入力、開発中の失敗と修正、実施できなかった操作の詳細は[初期の検収](early.md)・[初期の課題](early-issues.md)・[Lab 以降の課題](issues.md)で追える。N 番号は[非公開資料の対応表](evidence.md#非公開記録との対応)を参照。
