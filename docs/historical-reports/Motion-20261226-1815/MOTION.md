> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope Lab　操作と確認範囲　2026年12月26日
統括 /root と設計 [agent role]。親フォルダの承認済みSPEC・v3、12/26の追加依頼が基準。通常版・前回版・実データ・外部送信・署名と端末設定は変更しない。

入力中の視線と確定した値を保つ。押すとすぐ反応し、開始・完了・取消では次の本人作業と当日の行、次に数字と横棒がわかること。画面全体の再生成やタイマーによる保存待ちは、カーソル位置と逆操作を損なうため採用しない。既存のScopeMotionを共通化し、押下約0.13秒、行の開閉約0.2秒、進捗約0.26秒。Reduce Motion時には独自の移動・拡縮・数字の回転と補間を止め、文字や選択状態は残す。シートはOS標準を保ち、アプリ内の確認表示は入力を遮らず、保存処理に成功したときだけ戻り先に出す。連打、取消、エラー、再読込で検収する。

## 共有に関する本人決定　2026-12-26 18:20 JST
今後のMac・iPhone間の手動同期では、確認済みの学習概要とタスクの担当・活動・予定を共有する。報告原文と下書きは端末内に残す。今回の検収中は同期範囲を変えない。報告から抜き出した証拠文や設定の控えを一括で送らない。同期項目は許可した項目だけを個別に構成し、原文や下書きを含まないことを今後の試験条件とする。

既存のLAN同期はSharedMemo、保存済み日別ログ、ProjectPlanが対象。提案のままの「次の作業」と報告原文は端末内にあり、本人がタスクとして計画に登録した後の名称は既存の共有対象。現在は新規の担当・活動・予定情報が届かないため、受信側の分類次第でAI担当や未来日の作業が本人の今日の作業に入るリスクがある。実装時には受信側の未確認と本人担当を区別し、当日の分母と分子を両端末で照合する。今回のLabは送受信停止。
根拠は Workspace/Sources/PostCore/{LANSync,PostStore,DevArchive,Today,Report}.swift と Workspace/App/{ScopeView,Notebook,LabEnvironment}.swift。
