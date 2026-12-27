> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# 独立再検収　Scope 1.0 Build 35
2026年12月27日　6cdda08c

**日次進捗と追加行の再検収は合格。総合判定は保留。Dotでの再検収へ進める。通常版には導入しない。**

読み取り専用の独立Verifier `[agent role]` が返した判定を統括が記録した。設計は `[agent role]`、共通処理と試験は `[agent role]`、アプリ画面と再修正は統括、隔離SwiftUIの試験は `[agent role]` が担当した。Verifier自身は差分、暦、ハッシュ、ログのテスト名とID列、実画像、配布物を独立に照合した。ビルドと保存の実行は制作側が担当した。

## 何を再現し、何を変えたか

1. [旧版の再現](daily-red.log) は「書いて」を次の作業として保存すると6箇所が失敗した。検収は完了後と保存後の両方で、同じ完了行が残り、実践を次に示すことを条件にした。
2. 初稿 `9a1c7e34` では、完了した「追加の学習」の本文をタスク一覧で押すと基本行の後続を開けた。Verifierが差し戻し、[旧版クリック](daily-ui-board-red-20261227-101240-98088.log) で別IDへの接続を再現した。[修正](first-9a1c7e34/changes-to-final.diff) では同日の基本行だけに後続を割り当てた。[再操作](daily-ui-board-check-20261227-101243-98200.log) では追加完了本文を押しても編集を開始せず、クリック前後のPNGも同じだった。未完の追加行は自身、基本完了行は予約IDを開いた。復元した旧データで未完と完了が重なるときも既存の未完IDを編集できる。
3. [Macのホーム](daily-ui-20261227-100955-96201.log) の53ハッシュを照合。1160、320、390ptすべてで進捗は0→1→1→2→2→3→3、次の作業は体系→実践→復習→なし。プロセス97004から97251で6件を復元し、未完のIDを維持、保存した新IDは翌日に各1件。ホーム36枚と一覧5枚の[照合結果](daily-ui-6cdda08c-audit.log) を保存した。
4. 年越し、週休、1月3日から11日、うるう日、指定休養と月曜休みの1月2日から12日を暦計算で照合。[7プロセスの記録](verified/restart.log) では合成の旧版データ、単発のAgentic、学習の訂正・論理削除・復元、報告原文と保護用のダミーファイルが残った。
5. [試験と配布物](verified/audit.log) を照合。DebugとReleaseは各204合格、LANの3件でCancellationError、1件は待ち受け権限でスキップ。新規11件は両構成で全件合格。旧版と同じ197件はこの制作環境で結果も同じ。非LAN各202件合格、補助試験はメモリ内各4件合格。無失敗の判定には許可環境での全208件が必要。
6. 3 SDKで同じソースをビルド。通常版原本63件、旧版66件、候補67件を照合し、既存試験26ファイルはバイト一致。tar.gzの全69ファイルを元と比較した。別IDのSimulator専用ZIPは `4800f7b0`、Info.plistは `iphonesimulator`、`Scope 35 Check`、Build 35。

## 保留条件

この候補を実際にiOSで操作した証跡、開発用の正式署名、物理iPhoneおよび実際のMac・iPhone間の同期は未確認。Mac上の狭幅試験はMacだけの結果。Dotは [DOT.md](../DOT.md) に従い、後続保存後の1/3と実践40分、終了・再ログイン後の保持、全208件の無失敗・スキップなしを再確認する。
