> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Scope Build 31 / Dark 2026
2026-12-26 20:49 JST
候補 1c18638b. 53ファイルの再照合、Debug/Release各115/115、Mac/iPhone用署名と対象iPhoneプロファイル検査すべて合格。
変更は既存候補 b72e0314 の App/DevHome.swift と App/DevPostApp.swift の背景・パネル・罫線・トラック配色のみ。機能、保存、認証、文字・モーションは変更なし。
VS Code Dark 2026 editor #121314、terminal #191A1B を参照。合成データの実SwiftUIホーム画面 Mac/390ptを描画し、本人が配色承認（20:49）。iPhoneの画面はMac描画であり実機未確認。
元候補と旧版通常アプリ、実データ、認証を維持。実装候補のインストール前に既存ログイン確認、両端末終了、iPhone暗号化バックアップと停止時点の保存内容退避が必要。
復帰用Build30署名済みiPhoneアプリは Dot-Production-20261226-2043/Signed/Rollback-iPhone/Scope.app。iPhoneプロファイル期限は2026-12-31 18:22 JST。期限後は署名更新が必要。
Mac app installation completed: 2026-12-26T20:52:14+09:00

2026-12-26 21:05 JST: Finder iPhone 14 general page showed encrypted local backup checked, "このMacへの前回のバックアップ: 今日 21:04", restore button enabled, no active backup. Mac Build31 normal login screen observed; existing login confirmation pending. iPhone update not yet applied.
