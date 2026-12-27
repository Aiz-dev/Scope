# PostCore のテスト221件

[履歴の入口](README.md) · [候補別の実行結果](tests.md) · [課題と修正](issues.md) · [証拠の索引](evidence.md)

**FOLD＋LIGHT の結果は全行とも Debug 合格・Release 合格。** 28ファイルのメソッド定義と、制作側および Dot の `cbdf8044` の両構成の終了記録が、クラス名とメソッド名の組で一致した。番号はこの一覧内の参照用。メソッド名から公開ソースの定義行を開ける。

- **初出**は[実行一覧](tests.md)のうち両構成の結果を照合した全体試験で、現名称が最初に現れる段階。30 は基準時点で存在し、より早い時期の記録は[初期版](early.md)を参照。Lab は `e51adb73`、33 初稿は `2d507f3d`、34 初稿・再検・確認UI は順に `3533ad2e`・`acec0766`・`28da5fe8`、35 初稿は `9a1c7e34`、36 初稿・再検は `dbfd575a`・`a4aa6abc`。
- **過去の失敗・スキップ**には全体試験での例外と、各工程の開発用 XCTest ログで同名の失敗終了行があるものを記載。括弧内は結果を特定するログの短い名前。ファイル名の green や red によらず終了行を採用した。各工程の最終候補でその項目の合格を照合済み。「—」はこの範囲に該当する失敗記録がないことを示す。
- Build 32 までの `LearningTests.testCurriculumKeepsOnlyTheConfirmedIDAndDoesNotScheduleCatchup` は、33 で `testCurriculumKeepsTheFirstConfirmedIDAndDoesNotScheduleCatchup` に交替。旧名は当時の試験に含め、この表には現名称の1行だけを載せた。
- LAN の失敗・スキップは[実行環境と対象](tests.md#通信と再実行)を参照。試験中の失敗は現行の不具合件数に含めない。

## 投稿・日報・メモ・計画の保存

`PostStoreTests` · 19件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 001 | 30 | [testSaveUnclassifiedMemoAndExplicitRequest](../../Tests/PostCoreTests/PostStoreTests.swift#L16) | — |
| 002 | 30 | [testDeleteMemoIsLocalPersistentAndDoesNotResurrect](../../Tests/PostCoreTests/PostStoreTests.swift#L41) | — |
| 003 | 30 | [testLegacyMemoDecodesWithoutCustomCategoryOrSourceURL](../../Tests/PostCoreTests/PostStoreTests.swift#L77) | — |
| 004 | 30 | [testCustomCategoryAndSourceURLSurviveStoreRestart](../../Tests/PostCoreTests/PostStoreTests.swift#L88) | — |
| 005 | 30 | [testValidatedWebSourceURLs](../../Tests/PostCoreTests/PostStoreTests.swift#L106) | — |
| 006 | 30 | [testNotebookImportsOnlyCodeInOrderAndPreservesSource](../../Tests/PostCoreTests/PostStoreTests.swift#L118) | — |
| 007 | 30 | [testNotebookRejectsMissingOrMalformedCode](../../Tests/PostCoreTests/PostStoreTests.swift#L135) | — |
| 008 | 30 | [testNotebookRejectsOversizedInputAndCombinedSource](../../Tests/PostCoreTests/PostStoreTests.swift#L148) | — |
| 009 | 30 | [testOnlyRequestedQuestionsSurviveRestartWithAnswer](../../Tests/PostCoreTests/PostStoreTests.swift#L163) | — |
| 010 | 30 | [testReimportFailureAndExplicitRetry](../../Tests/PostCoreTests/PostStoreTests.swift#L189) | — |
| 011 | 30 | [testUnreadableFormatIsPreserved](../../Tests/PostCoreTests/PostStoreTests.swift#L224) | — |
| 012 | 30 | [testProjectResumeAfterReload](../../Tests/PostCoreTests/PostStoreTests.swift#L235) | — |
| 013 | 30 | [testIndependentProjectPlanAndLaunch](../../Tests/PostCoreTests/PostStoreTests.swift#L262) | — |
| 014 | 30 | [testTrashAndDuplicateAcrossLaunches](../../Tests/PostCoreTests/PostStoreTests.swift#L304) | — |
| 015 | 30 | [testAliasHistoryAndCompletionLog](../../Tests/PostCoreTests/PostStoreTests.swift#L333) | — |
| 016 | 30 | [testRestoreFailureDoesNotLoseTrash](../../Tests/PostCoreTests/PostStoreTests.swift#L362) | — |
| 017 | 30 | [testBuild17PlanAndLocalLaunchStayReadable](../../Tests/PostCoreTests/PostStoreTests.swift#L384) | — |
| 018 | 30 | [testHundredCompletionsDoNotDuplicateAcrossDays](../../Tests/PostCoreTests/PostStoreTests.swift#L396) | — |
| 019 | 30 | [testRejectedPlanLeavesLocalDataUntouched](../../Tests/PostCoreTests/PostStoreTests.swift#L412) | — |

## 日別ログと下書き

`Scope22Tests` · 5件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 020 | 30 | [testStaleDraftAfterRestartAndSecondIncomingUpdate](../../Tests/PostCoreTests/Scope22Tests.swift#L6) | — |
| 021 | 30 | [testLegacyDraftAndEmptyRows](../../Tests/PostCoreTests/Scope22Tests.swift#L35) | — |
| 022 | 30 | [testBothEditsToOneRowPreservedWithoutDuplicatingUntouchedRows](../../Tests/PostCoreTests/Scope22Tests.swift#L44) | — |
| 023 | 30 | [testResumeAndComposerIdentity](../../Tests/PostCoreTests/Scope22Tests.swift#L57) | — |
| 024 | 30 | [testDailySummaryAndSelectiveImport](../../Tests/PostCoreTests/Scope22Tests.swift#L73) | — |

## 再開・履歴・同期状態

`Scope23Tests` · 4件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 025 | 30 | [testResumeIgnoresManualOrderExceptPinnedAndExcludesPaused](../../Tests/PostCoreTests/Scope23Tests.swift#L6) | — |
| 026 | 30 | [testTagAndKeywordMatchSameEntryAndSupportRenames](../../Tests/PostCoreTests/Scope23Tests.swift#L21) | — |
| 027 | 30 | [testTimelineDeduplicatesImportsAndRetainsEdits](../../Tests/PostCoreTests/Scope23Tests.swift#L38) | — |
| 028 | 30 | [testProofBoundToRevisionAndConflictWins](../../Tests/PostCoreTests/Scope23Tests.swift#L53) | — |

## 一覧からの編集と同一性

`Scope24Tests` · 2件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 029 | 30 | [testEachHomeRowIdentifiesItsOwnLogItemEvenWhenTagsRepeat](../../Tests/PostCoreTests/Scope24Tests.swift#L6) | — |
| 030 | 30 | [testCompactEditorPreservesOptionalFieldsAndSiblingEntries](../../Tests/PostCoreTests/Scope24Tests.swift#L20) | — |

## 日課と単発の完了

`Scope25Tests` · 3件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 031 | 30 | [testExistingDevPathTaskCompletesForTodayOnlyAndKeepsDailyHistory](../../Tests/PostCoreTests/Scope25Tests.swift#L9) | — |
| 032 | 30 | [testDailyCompletionMovesToToDoWithoutOpeningOrChangingTheLog](../../Tests/PostCoreTests/Scope25Tests.swift#L32) | — |
| 033 | 30 | [testOrdinaryTaskStaysDoneAndEditingKeepsStepIDAndRecurrence](../../Tests/PostCoreTests/Scope25Tests.swift#L50) | — |

## 並び順と日課の登録

`Scope26Tests` · 3件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 034 | 30 | [testHomeStaysInOrderThroughBothDailyRoutinesThenOneOffThenResetsTomorrow](../../Tests/PostCoreTests/Scope26Tests.swift#L11) | — |
| 035 | 30 | [testCustomOrderWinsOverPinRecencyAndDoesNotOfferPausedProjects](../../Tests/PostCoreTests/Scope26Tests.swift#L41) | — |
| 036 | 30 | [testAddingStudyRoutinePreservesExistingTasksAndDoesNotRecreateItAfterIntentionalRemoval](../../Tests/PostCoreTests/Scope26Tests.swift#L53) | — |

## 案件なしのログ

`Scope27Tests` · 1件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 037 | 30 | [testGeneralLogWithoutProjectSurvivesReloadAndLeavesTaggedLogIntact](../../Tests/PostCoreTests/Scope27Tests.swift#L6) | — |

## 同日のログと日付変更

`Scope28Tests` · 1件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 038 | 30 | [testGeneralDraftOnTaggedDayPreservesBothEntriesAcrossDateChanges](../../Tests/PostCoreTests/Scope28Tests.swift#L6) | — |

## 通信・再送・互換性

`LANSyncTests` · 6件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 039 | 30 | [testPairedPeersAndRetryAfterLostReceipt](../../Tests/PostCoreTests/LANSyncTests.swift#L40) | — |
| 040 | 30 | [testTCPOnLoopback](../../Tests/PostCoreTests/LANSyncTests.swift#L106) | 待受制限下でスキップ |
| 041 | 30 | [testDaySyncRetryUpdateAndConflict](../../Tests/PostCoreTests/LANSyncTests.swift#L180) | 待受制限下で失敗 |
| 042 | 30 | [testManualMemoSyncCopiesBothDirectionsOnceAndKeepsOtherDataLocal](../../Tests/PostCoreTests/LANSyncTests.swift#L253) | 待受制限下で失敗 |
| 043 | 30 | [testOptionalMemoTitleReadsOlderMetadata](../../Tests/PostCoreTests/LANSyncTests.swift#L403) | — |
| 044 | 30 | [testPlansPinsRenameConflictAndLaunch](../../Tests/PostCoreTests/LANSyncTests.swift#L413) | 待受制限下で失敗 |

## 案件の活動と担当

`CaseTests` · 4件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 045 | Lab | [testRevisionFollowsRenameKeepsPreviousDecisionAndProtectsTaskOwnership](../../Tests/PostCoreTests/CaseTests.swift#L5) | — |
| 046 | Lab | [testCaseReferenceIsOptionalAndCannotUseLocalOrScriptURL](../../Tests/PostCoreTests/CaseTests.swift#L29) | — |
| 047 | Lab | [testUnclassifiedStepCanBeEditedWithoutJoiningHomeOrDuplicating](../../Tests/PostCoreTests/CaseTests.swift#L40) | — |
| 048 | Lab | [testListEditsDisplayedLogWhileDetailsKeepTheUnclassifiedStepAndPausedSteps](../../Tests/PostCoreTests/CaseTests.swift#L57) | — |

## 下書きの復元と破損時の保護

`DraftRecoveryTests` · 8件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 049 | Lab | [testRestartRestoresDayBothMemoScopesAndConflictingCopies](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L33) | — |
| 050 | Lab | [testExistingValuesAreNeverReplacedAndMissingValuesRecover](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L61) | — |
| 051 | Lab | [testOnlyWhitelistedDraftValuesAreReadOrBackedUp](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L81) | — |
| 052 | Lab | [testDeletingPrimaryAndCopiesDoesNotResurrectEither](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L99) | — |
| 053 | Lab | [testDamagedRecoveryIsReportedAndPreserved](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L124) | — |
| 054 | Lab | [testDamagedDefaultCannotReplaceValidRecovery](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L141) | Lab 失敗（recovery-corrupt-red、recovery-subset） |
| 055 | Lab | [testUnexpectedPreferenceInRecoveryIsRejectedWithoutPartialRestore](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L156) | — |
| 056 | Lab | [testFailedFileCommitDoesNotClearPrimaryOrAcknowledgeChanges](../../Tests/PostCoreTests/DraftRecoveryTests.swift#L173) | — |

## 旧形式との往復

`CompatibilityTests` · 8件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 057 | Lab | [testLegacyMemoDraftAndSchoolRecordSurviveSaveTrashRestore](../../Tests/PostCoreTests/CompatibilityTests.swift#L59) | — |
| 058 | Lab | [testLegacyPlanUndatedCompletionDoesNotBecomeTodaysActivity](../../Tests/PostCoreTests/CompatibilityTests.swift#L92) | — |
| 059 | Lab | [testLegacyDayAndBaselessDraftRequireReviewBeforeSavingBoth](../../Tests/PostCoreTests/CompatibilityTests.swift#L113) | — |
| 060 | Lab | [testMissingArchivesStartEmptyButCorruptionIsNotReplaced](../../Tests/PostCoreTests/CompatibilityTests.swift#L133) | — |
| 061 | Lab | [testMemoRetryAndConflictingRevisions](../../Tests/PostCoreTests/CompatibilityTests.swift#L188) | — |
| 062 | Lab | [testDayRetryAndConflictingDrafts](../../Tests/PostCoreTests/CompatibilityTests.swift#L208) | — |
| 063 | Lab | [testPlanRetryAndConflictingRenamePreserveLaunchAndRemoval](../../Tests/PostCoreTests/CompatibilityTests.swift#L229) | — |
| 064 | Lab | [testMemoTransferKeepsPrivateAttachmentLocalAndPreservesSharedCode](../../Tests/PostCoreTests/CompatibilityTests.swift#L262) | — |

## 複数ウインドウの下書き

`WindowDraftTests` · 6件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 065 | Lab | [testUntouchedWindowDoesNotDeleteDayOnNavigation](../../Tests/PostCoreTests/WindowDraftTests.swift#L16) | — |
| 066 | Lab | [testUntouchedCommonAndProjectMemosDoNotEraseOtherWindow](../../Tests/PostCoreTests/WindowDraftTests.swift#L29) | — |
| 067 | Lab | [testEditingTwoDayDraftsKeepsEachVersionAndItsSavedBase](../../Tests/PostCoreTests/WindowDraftTests.swift#L46) | — |
| 068 | Lab | [testConcurrentMemoTypingUpdatesOnlyOwnCopyAndSavingDoesNotEraseTheOther](../../Tests/PostCoreTests/WindowDraftTests.swift#L64) | — |
| 069 | Lab | [testStaleSaveCannotClearMoreRecentContent](../../Tests/PostCoreTests/WindowDraftTests.swift#L91) | — |
| 070 | Lab | [testUnreadableDayAndAlternatesCannotBeOverwritten](../../Tests/PostCoreTests/WindowDraftTests.swift#L104) | — |

## 保存の整合性と再読み込み

`WorkspaceTests` · 6件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 071 | Lab | [testRoundTripAndStaleWrite](../../Tests/PostCoreTests/WorkspaceTests.swift#L13) | — |
| 072 | Lab | [testCorruptAndFutureVersionAreReadOnly](../../Tests/PostCoreTests/WorkspaceTests.swift#L31) | — |
| 073 | Lab | [testOtherWindowChangesOwnerAndCalendarRolls](../../Tests/PostCoreTests/WorkspaceTests.swift#L43) | — |
| 074 | Lab | [testLocalRecoveryRestoresOnlyMissingPlansAndNeverOverwritesOtherDefaults](../../Tests/PostCoreTests/WorkspaceTests.swift#L59) | — |
| 075 | Lab | [testFutureDevDataRejectsSchemaBeforeAnyWrite](../../Tests/PostCoreTests/WorkspaceTests.swift#L77) | — |
| 076 | Lab | [testLongEmptyAndLargeQueuesKeepOneEntryPerAction](../../Tests/PostCoreTests/WorkspaceTests.swift#L91) | Lab 失敗（large-queue-red） |

## 今日の集計・日付・識別子

`TodayTests` · 16件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 077 | Lab | [testDayActivityIncludesDailyExactlyOncePerDate](../../Tests/PostCoreTests/TodayTests.swift#L9) | Lab 失敗（a-red） |
| 078 | Lab | [testSnapshotIsPersonalDeduplicatedAndOrdered](../../Tests/PostCoreTests/TodayTests.swift#L30) | — |
| 079 | Lab | [testFiveTasksProgressUndoRolloverAndReload](../../Tests/PostCoreTests/TodayTests.swift#L53) | — |
| 080 | Lab | [testSplitRetainsOriginalIdentityAndDeadlineWhenRescheduling](../../Tests/PostCoreTests/TodayTests.swift#L84) | — |
| 081 | Lab | [testConvertingCompletedDailyToOneOffKeepsTodayUndoableAndPreservesPreviousDays](../../Tests/PostCoreTests/TodayTests.swift#L118) | Lab 失敗（a-convert-red2） |
| 082 | Lab | [testAddEditOrderAndOneOffCompletionAcrossDates](../../Tests/PostCoreTests/TodayTests.swift#L130) | 34 初稿で失敗 |
| 083 | Lab | [testEditingLegacyTitleDoesNotCreateOrRewriteMetadata](../../Tests/PostCoreTests/TodayTests.swift#L172) | Lab 失敗（a-diff-red） |
| 084 | Lab | [testLegacyPlanEditorSavedOnlyDailyFlagCanUndoTodaysMarkOnce](../../Tests/PostCoreTests/TodayTests.swift#L191) | Lab 失敗（a-r1-red） |
| 085 | Lab | [testPreviousDailyDateAfterConvertingOnAnUnfinishedDay](../../Tests/PostCoreTests/TodayTests.swift#L216) | Lab 失敗（a-r1-red） |
| 086 | Lab | [testUnknownOneOffCompletionHasNoDatedCredit](../../Tests/PostCoreTests/TodayTests.swift#L230) | — |
| 087 | Lab | [testSameStepIDInDifferentPlansRetainsBothActionsWithIndependentCompletion](../../Tests/PostCoreTests/TodayTests.swift#L243) | Lab 失敗（a-r2-red）、34 初稿で失敗 |
| 088 | Lab | [testBothEditorsUseIdenticalOneOffConversionBeforeAndAfterStorage](../../Tests/PostCoreTests/TodayTests.swift#L267) | — |
| 089 | Lab | [testLogPickerCanSelectOneTaskPerProjectWhenStepIDsCollide](../../Tests/PostCoreTests/TodayTests.swift#L314) | Lab 失敗（a-r3-red2） |
| 090 | Lab | [testBulkImportCollidingTasksSurvivesReloadRenameAndReimport](../../Tests/PostCoreTests/TodayTests.swift#L339) | Lab 失敗（a-r3-red2） |
| 091 | Lab | [testLegacyImportedRowsWithAliasesOnlySuppressTheirOwnProject](../../Tests/PostCoreTests/TodayTests.swift#L362) | Lab 失敗（a-r3-red2） |
| 092 | Lab | [testCombiningDraftsKeepsEachProjectsOriginalImportedStepID](../../Tests/PostCoreTests/TodayTests.swift#L377) | Lab 失敗（a-r3-red2） |

## 学習状態と根拠

`LearningTests` · 9件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 093 | 33 初稿 | [testCurriculumKeepsTheFirstConfirmedIDAndDoesNotScheduleCatchup](../../Tests/PostCoreTests/LearningTests.swift#L6) | — |
| 094 | Lab | [testUnconfirmedFieldsRemainUnconfirmedAndCannotProduceAnOfficialID](../../Tests/PostCoreTests/LearningTests.swift#L27) | — |
| 095 | Lab | [testAssistedExplanationAndCodexTestsNeverCreditPersonalImplementation](../../Tests/PostCoreTests/LearningTests.swift#L54) | — |
| 096 | Lab | [testIndependentSkillNeedsPersonalEvidenceAndOnlyCreditsThatSkill](../../Tests/PostCoreTests/LearningTests.swift#L79) | — |
| 097 | Lab | [testUnsupportedOrNegatedClaimsDoNotTurnIntoPersonalProof](../../Tests/PostCoreTests/LearningTests.swift#L98) | Lab 失敗（unclassified-concurrent、unclassified-green） |
| 098 | Lab | [testPlannedDatesAndAIOnlyWorkStayOutOfConfirmedPersonalResults](../../Tests/PostCoreTests/LearningTests.swift#L109) | — |
| 099 | Lab | [testChangingReviewStatusNeverTurnsAPlanIntoAnObservedDay](../../Tests/PostCoreTests/LearningTests.swift#L126) | — |
| 100 | Lab | [testRetentionNeedsDatedLaterIndependentEvidence](../../Tests/PostCoreTests/LearningTests.swift#L148) | — |
| 101 | Lab | [testAppendPreservesHistoryAndUsesLatestPerThemeOrConfirmedUnit](../../Tests/PostCoreTests/LearningTests.swift#L175) | — |

## 報告抽出・確認・重複防止

`ReportTests` · 14件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 102 | Lab | [testApprovedReportNeedsConfirmationAndIsIdempotent](../../Tests/PostCoreTests/ReportTests.swift#L7) | — |
| 103 | Lab | [testDifferentContextsWithinOneSentenceAndExcludedOrEditedFields](../../Tests/PostCoreTests/ReportTests.swift#L36) | — |
| 104 | Lab | [testMixedProjectReportNoPartialWritesAndManualChangesAreRetained](../../Tests/PostCoreTests/ReportTests.swift#L53) | — |
| 105 | Lab | [testUncertainNegatedAIAndNumericalResultsNeverProveAchievement](../../Tests/PostCoreTests/ReportTests.swift#L72) | — |
| 106 | Lab | [testCancelledAndInterruptedImportWritesNothingThenReopensExactlyOnce](../../Tests/PostCoreTests/ReportTests.swift#L80) | — |
| 107 | Lab | [testUncertainAttendanceDoesNotBecomeStudiedAfterReview](../../Tests/PostCoreTests/ReportTests.swift#L99) | Lab 失敗（attribution-red） |
| 108 | Lab | [testAttributionAndSupportCarryAcrossCommaButNotAcrossSubjects](../../Tests/PostCoreTests/ReportTests.swift#L109) | Lab 失敗（attribution-red） |
| 109 | Lab | [testGeneratedCodeWithObjectBetweenSubjectAndVerbIsNeverPersonal](../../Tests/PostCoreTests/ReportTests.swift#L124) | Lab 失敗（attribution-red） |
| 110 | Lab | [testRetiredProjectReportsStayReadableAndNeverReattachToNewNamesake](../../Tests/PostCoreTests/ReportTests.swift#L136) | — |
| 111 | Lab | [testPunctuationInsideTitleAndCriterionPreservedUntilNextLabel](../../Tests/PostCoreTests/ReportTests.swift#L162) | Lab 失敗（report-followup-red） |
| 112 | Lab | [testFollowupReviewDoesNotEraseEarlierEvidenceOrInventProof](../../Tests/PostCoreTests/ReportTests.swift#L172) | Lab 失敗（report-followup-red） |
| 113 | Lab | [testProposedNextRetainsAttributionEvenAfterManualPromotion](../../Tests/PostCoreTests/ReportTests.swift#L192) | Lab 失敗（next-owner-red） |
| 114 | Lab | [testSeparateSupportForExplanationAndImplementation](../../Tests/PostCoreTests/ReportTests.swift#L213) | Lab 失敗（hint-red） |
| 115 | Lab | [testUnconfirmedOrHintedSourceCannotBecomeProofByChangingTheCategory](../../Tests/PostCoreTests/ReportTests.swift#L230) | Lab 失敗（promote-red） |

## 支援と実装者の区別

`LearningAttributionTests` · 6件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 116 | 33 初稿 | [testQualifiedClaimsDoNotEarnPersonalCredit](../../Tests/PostCoreTests/LearningAttributionTests.swift#L6) | 33 失敗（learning-attribution-red） |
| 117 | 33 初稿 | [testUnsupportedClaimsAtDirectEntry](../../Tests/PostCoreTests/LearningAttributionTests.swift#L29) | 33 失敗（learning-attribution-red） |
| 118 | 33 初稿 | [testScoreAndAuthorshipAreSeparateForAConfirmedUnit](../../Tests/PostCoreTests/LearningAttributionTests.swift#L40) | 33 失敗（learning-attribution-red） |
| 119 | 33 初稿 | [testEditingTheCategoryOrTextCannotDropSourceQualifiers](../../Tests/PostCoreTests/LearningAttributionTests.swift#L56) | 33 失敗（learning-attribution-red） |
| 120 | 33 初稿 | [testExplanationSupportAndPermittedDocumentationAreDistinct](../../Tests/PostCoreTests/LearningAttributionTests.swift#L72) | — |
| 121 | 33 初稿 | [testLegacyEvidenceAndDetailedClassificationsRemainReadable](../../Tests/PostCoreTests/LearningAttributionTests.swift#L92) | — |

## 単元と章の整合性

`LearningV1Tests` · 9件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 122 | 33 初稿 | [testChapterAndUnitAgreementAndExplicitReportID](../../Tests/PostCoreTests/LearningV1Tests.swift#L8) | 33 失敗（learning-red） |
| 123 | 33 初稿 | [testInvalidReportUnitsAndConflictsStopBeforeWrite](../../Tests/PostCoreTests/LearningV1Tests.swift#L33) | 33 失敗（learning-red） |
| 124 | 33 初稿 | [testSameNamedUnitNotesDoNotOverwriteOtherUnits](../../Tests/PostCoreTests/LearningV1Tests.swift#L46) | 33 失敗（learning-red） |
| 125 | 33 初稿 | [testU01RequiresIndependentUnderstandingAndReading](../../Tests/PostCoreTests/LearningV1Tests.swift#L66) | 33 失敗（learning-red） |
| 126 | 33 初稿 | [testConfirmedCatalogAndUnstartedProgressAreIndependent](../../Tests/PostCoreTests/LearningV1Tests.swift#L78) | — |
| 127 | 33 初稿 | [testExplicitUnitOnlyAndNextWorkAreReviewedWithoutAppointingAProject](../../Tests/PostCoreTests/LearningV1Tests.swift#L118) | — |
| 128 | 33 初稿 | [testLaterDateMustFollowAttainmentAndAllRequiredSkillsMustBeCorrect](../../Tests/PostCoreTests/LearningV1Tests.swift#L137) | — |
| 129 | 33 初稿 | [testOldUnitAndScorelessHistoryRemainReadable](../../Tests/PostCoreTests/LearningV1Tests.swift#L157) | — |
| 130 | 33 初稿 | [testFirstTitleWithPunctuationAndWrongInlineChapter](../../Tests/PostCoreTests/LearningV1Tests.swift#L169) | 33 失敗（learning-additional-red） |

## 削除・初期化・復元

`ManagementTests` · 4件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 131 | 33 初稿 | [testDeleteKeepsHistoryButHidesFormerNamesFromManagement](../../Tests/PostCoreTests/ManagementTests.swift#L9) | 33 失敗（management-red） |
| 132 | 33 初稿 | [testResetBackupFailureAndRestore](../../Tests/PostCoreTests/ManagementTests.swift#L19) | — |
| 133 | 33 初稿 | [testRenamingOntoDeletedNameDoesNotOfferOldNext](../../Tests/PostCoreTests/ManagementTests.swift#L64) | 33 失敗（management-verify-red） |
| 134 | 33 初稿 | [testFullRestoreCannotJoinIndependentSecondReset](../../Tests/PostCoreTests/ManagementTests.swift#L76) | 33 失敗（management-verify-red） |

## 復元の競合と旧データ保護

`ManagementSafetyTests` · 11件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 135 | 33 初稿 | [testDeleteAllAliasesAndRestoreOnlyTargetPreservingConcurrentEdits](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L93) | — |
| 136 | 33 初稿 | [testLegacyMemoOnlyProjectDeletionAndReversal](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L141) | — |
| 137 | 33 初稿 | [testRecreatedNameCannotBeOverwrittenByPriorRestore](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L154) | — |
| 138 | 33 初稿 | [testRepeatedResetAndRestoreDoNotResurrectLogActionsOrOldCheckpoints](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L168) | 33 失敗（management-verify-green） |
| 139 | 33 初稿 | [testInterruptedResetRestoresExactOriginalBytesBeforeAcceptingAnotherAction](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L218) | — |
| 140 | 33 初稿 | [testCorruptBackupOrMissingPendingRecordCannotOverwriteLiveImage](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L235) | — |
| 141 | 33 初稿 | [testRejectsEmptyIDWrongRecordAndRestoringDeletedItemAfterReset](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L255) | — |
| 142 | 33 初稿 | [testDeleteCannotTargetAliasAndStripLivePlanMetadata](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L270) | 33 失敗（safety-red） |
| 143 | 33 初稿 | [testDeletingActiveTodoClearsOnlyMatchingStart](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L279) | 33 失敗（safety-red） |
| 144 | 33 初稿 | [testRestoredWorkspaceCannotJoinSimultaneouslyResetPeer](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L293) | 33 失敗（safety-red） |
| 145 | 33 初稿 | [testRenamingToDeletedAliasKeepsLogButDoesNotReviveItsAction](../../Tests/PostCoreTests/ManagementSafetyTests.swift#L310) | — |

## 世代と同期制御

`ManagementSyncTests` · 8件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 146 | 33 初稿 | [testOldClientCannotFetchOrPushPlansAfterReset](../../Tests/PostCoreTests/ManagementSyncTests.swift#L58) | 33 失敗（sync33-wire-red） |
| 147 | 33 初稿 | [testMismatchedGenerationsBlockOnlyPlansInBothDirections](../../Tests/PostCoreTests/ManagementSyncTests.swift#L75) | — |
| 148 | 33 初稿 | [testSameGenerationAndLegacyBidirectionalThenNoChanges](../../Tests/PostCoreTests/ManagementSyncTests.swift#L103) | — |
| 149 | 33 初稿 | [testRemovedNamesAliasesAndRecreatedPlanCannotRecoverPeerTasks](../../Tests/PostCoreTests/ManagementSyncTests.swift#L122) | — |
| 150 | 33 初稿 | [testResetBetweenInventoryAndReadRejectsOldRequest](../../Tests/PostCoreTests/ManagementSyncTests.swift#L143) | — |
| 151 | 33 初稿 | [testFullRestoreDoesNotJoinPeerThatResetAgain](../../Tests/PostCoreTests/ManagementSyncTests.swift#L157) | — |
| 152 | 33 | [testInterruptedSyncWithDamagedMarker](../../Tests/PostCoreTests/ManagementSyncTests.swift#L226) | 33 失敗（sync-recovery-red） |
| 153 | 33 | [testInterruptedSyncWithNewArchiveAndOldPreferences](../../Tests/PostCoreTests/ManagementSyncTests.swift#L229) | 33 失敗（sync-recovery-red） |

## 日課と案件なしの作業

`PersonalTasksTests` · 10件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 154 | 33 初稿 | [testRoutineDailyHistoryRoundTrip](../../Tests/PostCoreTests/PersonalTasksTests.swift#L31) | 33 失敗（personal-red） |
| 155 | 33 初稿 | [testSingleCompletionRoundTrip](../../Tests/PostCoreTests/PersonalTasksTests.swift#L35) | 33 失敗（personal-red） |
| 156 | 33 初稿 | [testExplicitSixDayScheduleAndRestBoundaries](../../Tests/PostCoreTests/PersonalTasksTests.swift#L48) | — |
| 157 | 33 初稿 | [testChangingWeekdayPausesAndUndoPreservesPriorHistory](../../Tests/PostCoreTests/PersonalTasksTests.swift#L72) | — |
| 158 | 33 初稿 | [testInvalidInputCannotPartlyUpdateTasksOrCalendar](../../Tests/PostCoreTests/PersonalTasksTests.swift#L96) | — |
| 159 | 33 初稿 | [testSingleWithoutActivityEditUndoAndIsolation](../../Tests/PostCoreTests/PersonalTasksTests.swift#L113) | — |
| 160 | 33 初稿 | [testStartedSingleAndReschedulingDoNotCopyHandoffOrAffectRoutines](../../Tests/PostCoreTests/PersonalTasksTests.swift#L146) | — |
| 161 | 33 初稿 | [testOldDataAndReloadPreserveLearningAndLibrary](../../Tests/PostCoreTests/PersonalTasksTests.swift#L168) | — |
| 162 | 33 初稿 | [testHomePrefersStartedThenPendingAndSeparatesProgress](../../Tests/PostCoreTests/PersonalTasksTests.swift#L197) | — |
| 163 | 33 初稿 | [testExplicitHandoffIncludesOnlyPersonalSinglesWithoutActivity](../../Tests/PostCoreTests/PersonalTasksTests.swift#L222) | 33 失敗（personal-handoff-red-actual） |

## 学習から今日への登録

`TodayTransferTests` · 5件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 164 | 33 初稿 | [testLearningRepeatFromBothTabsDoesNotRecogniseMastery](../../Tests/PostCoreTests/TodayTransferTests.swift#L8) | — |
| 165 | 33 初稿 | [testFromProjectPreservesIdentityAndDeadlineSkipsDelegated](../../Tests/PostCoreTests/TodayTransferTests.swift#L24) | — |
| 166 | 33 初稿 | [testNoResurrectionWithoutLearningProjectAndNoRoutineCarry](../../Tests/PostCoreTests/TodayTransferTests.swift#L39) | — |
| 167 | 33 | [testFirstLessonContinuesAfterBlankNextWorkWithoutMergingExplicitWork](../../Tests/PostCoreTests/TodayTransferTests.swift#L55) | 33 失敗（transfer-fix-red） |
| 168 | 33 | [testPlainFirstLessonMatchesInitialTitleAfterRenameAndAcrossTabs](../../Tests/PostCoreTests/TodayTransferTests.swift#L82) | 33 失敗（transfer-fix-red） |

## 具体的な次の作業

`StudyActionTests` · 14件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 169 | 34 初稿 | [testReconfigurationCreatesConcreteWorkNotRecurringChecks](../../Tests/PostCoreTests/StudyActionTests.swift#L9) | 34 失敗（actions-red） |
| 170 | 34 初稿 | [testInterruptedWorkRoundTripsThenIsRetiredWithoutFabricatingSuccessor](../../Tests/PostCoreTests/StudyActionTests.swift#L45) | — |
| 171 | 34 初稿 | [testRestSkipsOnlyStudyAndKeepsUnfinishedManualRows](../../Tests/PostCoreTests/StudyActionTests.swift#L84) | 34 失敗（carry-red） |
| 172 | 34 初稿 | [testLegacyCalendarAndDailyCompletionArePreservedWithoutExtraChecks](../../Tests/PostCoreTests/StudyActionTests.swift#L107) | — |
| 173 | 34 初稿 | [testSpecificHandoffEditingKeepsIDAndRejectsVagueOrDelegatedText](../../Tests/PostCoreTests/StudyActionTests.swift#L128) | — |
| 174 | 34 初稿 | [testExistingU01ProjectTransferKeepsOwnerAndIDWithoutAnotherRow](../../Tests/PostCoreTests/StudyActionTests.swift#L148) | — |
| 175 | 34 初稿 | [testSuggestionsNeedConfirmationDoNotGrantCreditOrRestoreCompletedWork](../../Tests/PostCoreTests/StudyActionTests.swift#L167) | 34 失敗（ambiguous-report） |
| 176 | 34 再検 | [testRenameOfFirstLessonStillRecognizesBothTransfersAndNeverRevivesIt](../../Tests/PostCoreTests/StudyActionTests.swift#L200) | — |
| 177 | 34 再検 | [testExplicitAdditionalTransferRemainsVisibleAndEditsOnlyItsOwnID](../../Tests/PostCoreTests/StudyActionTests.swift#L212) | — |
| 178 | 34 再検 | [testProjectSuggestionConsumedWithStageAndProjectUndoBoundaries](../../Tests/PostCoreTests/StudyActionTests.swift#L234) | — |
| 179 | 34 再検 | [testAgenticProjectCarriesOnHomeOnlyNotCalendar](../../Tests/PostCoreTests/StudyActionTests.swift#L270) | — |
| 180 | 34 再検 | [testHomeSelectionOfSuggestionConsumesOneSourceAndRefusesRepeat](../../Tests/PostCoreTests/StudyActionTests.swift#L281) | — |
| 181 | 34 再検 | [testBuild33TransferOfLaterUnitKeepsItsOwnerWithoutRepeatingFirstDayOrAProposal](../../Tests/PostCoreTests/StudyActionTests.swift#L301) | 34 失敗（legacy-red） |
| 182 | 34 確認UI | [testPlanEditorCannotRecurReopenDelegateOrSilentlyEraseStudy](../../Tests/PostCoreTests/StudyActionTests.swift#L322) | 34 失敗（settings-red） |

## 学習履歴の訂正と復元

`LearningHistoryTests` · 15件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 183 | 34 初稿 | [testDeletedSourceAndNextOnlyReportDoNotKeepCreditOnReload](../../Tests/PostCoreTests/LearningHistoryTests.swift#L21) | 34 失敗（records-red） |
| 184 | 34 初稿 | [testEditDeleteRestoreAllAxesAndKeepReportLinkAndLocalData](../../Tests/PostCoreTests/LearningHistoryTests.swift#L43) | — |
| 185 | 34 初稿 | [testDeletingRenamedMiddleAndRestoringInAnyOrderKeepsOneHistory](../../Tests/PostCoreTests/LearningHistoryTests.swift#L82) | — |
| 186 | 34 初稿 | [testDeleteAndRestoreLatestRevealsPriorEvidenceAndDoesNotReplaceLaterRecords](../../Tests/PostCoreTests/LearningHistoryTests.swift#L100) | — |
| 187 | 34 初稿 | [testEditSourcePropagatesOnlyInheritedEvidenceAcrossFollowUps](../../Tests/PostCoreTests/LearningHistoryTests.swift#L117) | — |
| 188 | 34 初稿 | [testReportAfterDeletionCannotCopyCreditAndReimportCannotReviveRecord](../../Tests/PostCoreTests/LearningHistoryTests.swift#L143) | — |
| 189 | 34 初稿 | [testStaleEditorInvalidIdentityAndStaleAppendCannotOverwriteCorrection](../../Tests/PostCoreTests/LearningHistoryTests.swift#L169) | — |
| 190 | 34 初稿 | [testArchiveRoundTripAndCompetingWindowPreserveFilesAndReports](../../Tests/PostCoreTests/LearningHistoryTests.swift#L194) | — |
| 191 | 34 初稿 | [testEditingAnInheritedRowDuringDeletionKeepsItsOwnNewFieldsAfterRestoringParent](../../Tests/PostCoreTests/LearningHistoryTests.swift#L222) | — |
| 192 | 34 初稿 | [testBadLegacyEntryIsRestorableWithoutCountingAndDuplicateIdentityIsRejected](../../Tests/PostCoreTests/LearningHistoryTests.swift#L241) | — |
| 193 | 34 初稿 | [testUndoNeverMovesAParentBeforeAVisibleLaterRevision](../../Tests/PostCoreTests/LearningHistoryTests.swift#L255) | — |
| 194 | 34 再検 | [testTwoReportsExplicitlyConfirmingTheSameAttendanceAreIndependent](../../Tests/PostCoreTests/LearningHistoryTests.swift#L286) | 34 失敗（records-proof-unit-red） |
| 195 | 34 再検 | [testUnselectedAttendanceAndNextOnlyReportCannotReplaceDeletedEvidence](../../Tests/PostCoreTests/LearningHistoryTests.swift#L305) | — |
| 196 | 34 再検 | [testBuild33ConfirmedFieldsSurviveAnAncestorCorrectionThroughANextOnlyReport](../../Tests/PostCoreTests/LearningHistoryTests.swift#L318) | 34 失敗（records-proof-unit-red） |
| 197 | 34 再検 | [testChangingParentToNotStartedDoesNotInvalidateLaterConfirmedAttendance](../../Tests/PostCoreTests/LearningHistoryTests.swift#L345) | 34 失敗（records-proof-state-red） |

## 完了の維持と翌日予約

`DailyProgressTests` · 11件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 198 | 35 初稿 | [testDotCompletedTheoryKeepsOneOfThreeAndPracticeNextAfterRecordingSuccessor](../../Tests/PostCoreTests/DailyProgressTests.swift#L15) | 35 失敗（daily-red） |
| 199 | 35 初稿 | [testEachSuccessorSurvivesReloadWithDailyOrderAndDifferentIDs](../../Tests/PostCoreTests/DailyProgressTests.swift#L39) | — |
| 200 | 35 初稿 | [testInterruptedWorkKeepsIDAndEmptyStageStartsToday](../../Tests/PostCoreTests/DailyProgressTests.swift#L68) | — |
| 201 | 35 初稿 | [testCalendarSkipsWeeklyBreakVacationAndAdjacentPauses](../../Tests/PostCoreTests/DailyProgressTests.swift#L87) | — |
| 202 | 35 初稿 | [testVacationPreservesScheduledIDAfterEditingAndRefusesDuplicateOrEarlyToggle](../../Tests/PostCoreTests/DailyProgressTests.swift#L100) | — |
| 203 | 35 初稿 | [testProjectOwnedCompletionAlsoSchedulesPersonalSuccessorForNextStudyDay](../../Tests/PostCoreTests/DailyProgressTests.swift#L129) | — |
| 204 | 35 初稿 | [testExplicitAdditionDoesNotRevokeOrEarnDailyProgress](../../Tests/PostCoreTests/DailyProgressTests.swift#L151) | — |
| 205 | 35 初稿 | [testExplicitAdditionCanBeCheckedAndUndoneIndependentlyOfDailyWork](../../Tests/PostCoreTests/DailyProgressTests.swift#L179) | 35 失敗（daily-extra-red） |
| 206 | 35 | [testOnlyTheDailyCompletionCanEditItsReservedSuccessor](../../Tests/PostCoreTests/DailyProgressTests.swift#L207) | — |
| 207 | 35 初稿 | [testRestoredUnmarkedRowsPreferTodaysCompletionAndKeepOtherIDs](../../Tests/PostCoreTests/DailyProgressTests.swift#L225) | 35 失敗（daily-extra-red） |
| 208 | 35 初稿 | [testManualAndAgenticStillAppearDuringBreak](../../Tests/PostCoreTests/DailyProgressTests.swift#L245) | — |

## 起動時の復旧と重複防止

`OpeningRecoveryTests` · 13件

| No. | 初出 | テスト | 過去の失敗・スキップ |
| ---: | --- | --- | --- |
| 209 | 36 初稿 | [testBuild33UnconfirmedU01MigratesToThreeStagesWithoutGrantingCredit](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L31) | 36 失敗（core-red） |
| 210 | 36 初稿 | [testBuild35OnlyDeletedUnconfirmedU01RecoversOnceAcrossTwoRestarts](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L50) | 36 失敗（core-red） |
| 211 | 36 初稿 | [testDeletedRecordRestoresItsOwnIDWithoutChangingTasksReportsOrCredit](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L72) | — |
| 212 | 36 初稿 | [testAttendanceEvidenceExplicitNextAndLaterUnitsPreventAutomaticOpening](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L99) | — |
| 213 | 36 初稿 | [testRemainingU02TakesPrecedenceAfterDeletingOrRestoringU01](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L128) | — |
| 214 | 36 初稿 | [testNoGeneralReseedingOfChangedRowsDeletedProjectOrCheckedTasks](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L145) | 36 失敗（core-extra-red） |
| 215 | 36 初稿 | [testOpeningNeverReusesCompletedRenamedReservedAdditionalOrDelegatedLessons](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L174) | — |
| 216 | 36 初稿 | [testCurrentAndFutureProjectTransfersDoNotDuplicateOrDisplaceWork](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L203) | — |
| 217 | 36 初稿 | [testOpeningRespectsWeeklyRestVacationAndCustomPauses](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L220) | — |
| 218 | 36 初稿 | [testRestoredUnconfirmedU01DoesNotHideU02InProgressWithEmptyNext](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L234) | 36 失敗（core-focus-red） |
| 219 | 36 初稿 | [testTodaysU02ActionTakesPrecedenceOverUnconfirmedU01](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L250) | 36 失敗（core-focus-red） |
| 220 | 36 再検 | [testNewIndependentBlankDoesNotEraseEarlierU01ForOpeningOrReviveOldCredit](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L266) | 36 失敗（core-history-red） |
| 221 | 36 再検 | [testCorrectedOrDeletedEarlierRowDoesNotBlockOpeningWithBlankU01](../../Tests/PostCoreTests/OpeningRecoveryTests.swift#L291) | — |
