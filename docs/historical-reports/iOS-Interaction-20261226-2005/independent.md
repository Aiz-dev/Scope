> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# iOS操作の記録と修正　独立検収結果

12月26日。統括が独立Verifierの判定と再現範囲を記録。

- [専用Simulator](Simulator.md)で開始2/5、完了3/5、次の案件、取消2/5、バー、メモ変換中の閉じ直しと再編集、報告の取消・確定・重複防止を確認。S3.1、S3.2はこの操作範囲で合格。独立担当が照合できたのは転記と実装で、再操作や画像の独自取得は行っていない。中断中に5/5になった場面は遷移の証拠から除外した。
- 4bc22b48はタスク以外の4画面で2つのタブが選択済みになり、完了一覧にも選択属性が付いた。[旧版](Validation/selected-red.log)で5件中4件失敗。[修正差分](changes.diff)は2ファイルのアクセシビリティ情報に限定。[1acaa6c9](Validation/selected-green.log)は5件合格。独立担当も旧版と新版の差を再現。個別タスクの状態は維持した。
- [54ファイル](verified.sha256)と[署名済みファイル](signed.sha256)を照合。Mac・Simulatorのローカル署名を再検証。1acaa6c9では実行中の5画面、開閉、VoiceOverと実機操作が残る。動きの低減・文字サイズの追加観察は統括が旧版の専用Simulatorで行ったもの。M4.3は部分合格。
