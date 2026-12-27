> Public-safe copy of a historical development record. Private paths, configuration and individual schedule details may be omitted. Referenced raw visuals and logs remain in the private archive rather than this repository.

# Mac実際の起動不具合再現 2026-12-27 15:10 JST
対象: 正式署名・導入済みScope v6.0 Build 36（4719ba63）。対象の正確な~/Applications/Scope.appを起動。開始前は実プロセスが存在せず、Reduce Motionのdefaults設定も未設定。最初にウインドウが観測できた起動634msから、認証欄とv6.0 Build 36が表示され、/Λは観測できない。1036ms、2053msでも同じ。対象ウインドウの画像のみ保存。認証入力・データ・設定変更なし。

原因候補（未確定）：ScopeRoot.prepareLaunchMark() で session.claimLaunchMark() が canShowLaunchMark より先に評価される。初回onAppear時にscenePhaseがbackgroundの場合は一度きりのフラグを消費した後、演出を表示せず終了する。canShowLaunchMarkのonChangeはallowed=falseの時しか処理を行わず、ウインドウが表示可能になっても再試行されない。合成ホストはscenePhaseをactiveに固定していたため、この実環境差をカバーしていない可能性がある。実際のscenePhase遷移のログで原因を確定すること。

必要な完了条件：隔離した実Mac GUIアプリのプロセス完全終了→起動を録画し、初回ウインドウ表示後の描画・完成静止・フェード・認証切替を確認。background→inactive→activeにおける未表示claim、レース、再ロック・新規ウインドウ・Reduce Motion・tap skipも回帰試験。iOS正常動作と認証/データは保持。通常版の更新は別途承認。
