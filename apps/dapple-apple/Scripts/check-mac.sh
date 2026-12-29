#!/bin/bash
# Simulator only. Do not pass a device destination or provisioning arguments.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodebuild >/dev/null || ! command -v xcrun >/dev/null; then
    echo "Open Dapple.xcodeproj on a Mac with Xcode and an installed iOS 17+ Simulator." >&2
    exit 2
fi
work="$(mktemp -d "${TMPDIR:-/tmp}/Dapple-check.XXXXXXXX")"
echo "Logs, test reports and screen captures will be in $work"
xcrun swift Scripts/check-project.swift | tee "$work/project.txt"
xcodebuild -version | tee "$work/xcode.txt"
if ! xcrun --sdk iphonesimulator metal --version > "$work/metal.txt" 2>&1; then
    echo "Metal compiler check unavailable. If shader compilation fails, check Xcode > Settings > Components > Metal Toolchain." >&2
fi
xcrun simctl list devices available -j | xcrun swift Scripts/SimulatorTargets.swift > "$work/targets.tsv"

common=(-project Dapple.xcodeproj -scheme Dapple -derivedDataPath "$work/DerivedData" DEVELOPMENT_TEAM=)
xcodebuild "${common[@]}" -configuration Release -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build \
    2>&1 | tee "$work/release.log"

phone=0
legacy=0
pad=0
failed=0
while IFS=$'\t' read -r kind identifier version name; do
    echo "Testing $name, $version"
    case "$kind" in
        phone) phone=1 ;;
        legacy-phone) legacy=1 ;;
        pad) pad=1 ;;
    esac
    if ! xcodebuild "${common[@]}" -configuration Debug -sdk iphonesimulator \
        -destination "platform=iOS Simulator,id=$identifier" \
        -parallel-testing-enabled NO -resultBundlePath "$work/$kind.xcresult" \
        CODE_SIGN_IDENTITY=- test </dev/null 2>&1 | tee "$work/$kind.log"; then
        failed=1
        continue
    fi
    # Keep an empty or partially configured scheme from passing silently.
    for test in testCloseRelaunchUndoRedoStarterAndToolMemory testAdjustDrawCloseColdResumeAndDiscardedUndoCache \
        testLibraryPaintHistoryAndColdResume testMovementFocusRotationAndCleanDismissal \
        testClippedAwningAndColorAfterEraser testLargeTypeDarkControls \
        testAnchoredBrushStripColorShortcutAndHistory testPullDownTrayKeepsPigmentHistoryAndTool testMixColorAndResume \
        testWheelPreviewCommitsOnceBeforeDrawingSuspendingOrClosing \
        testOpeningUsesTheActualPrintThenLandsExactlyOnFit testOpeningRejectsOffscreenInvalidAndPreRotationLocations \
        testFailedOpenClearsThePrintAndReenablesBrowsing testPrintOriginFollowsHostScrollingAndDetachment \
        testOpeningPrintCannotSwitchDocumentsBlockRecoveryOrSurviveAStaleCallback \
        testAllPagesOpenAndRefitUprightAcrossOrientationChanges testScenicPagesOpenInLandscapeAndReturnToFit \
        testTabletToolbarsShareTheSafeCenterAndSpreadTheirTargets \
        testTabletFitKeepsCenteredPaperClearOfControlsAndAllMenuChoices \
        testFillDrawAboveControlsAndRestoreFit testSoftwareFillHasNoGapWithToolsVisible \
        testWriterRetainsRecoveryGateAndAcceptsSubsequentEdits \
        testEveryPageClipsAndKeepsIndependentUndoAcrossRelaunch testAllBundledImagesAndGalleryThumbnailsDecode \
        testRecoveryCanBeCancelledAndDoesNotBlockAnotherPage testLibraryLevelsFavoritesAndFinishedDrawing \
        testCarouselPaywallCancelActivateAndExpire testHomeFeatureDestinations testPremiumPageRequiresSessionAfterColdLaunch \
        testHomeAndVisualStudioRoutes testHomeBadgesAndCompactPremiumInvitation \
        testDraftSaveAndDiscardWaitForInFlightAutosave \
        testJournalAndBookUseOneDrawingWithProtectedNotesAcrossLaunch \
        testTodayHonorsTheLinkedDrawingAndNeverSubstitutesALockedOrMissingPage \
        testPortfolioExportRequiresPreviewAndKeepsPageCount testTodayJournalDrawReflectColdReturnEditAndDelete \
        testQuickJournalSaveAndRecoverAColorOnlyDraft \
        testBookCurlHasOneOrTwoFacesAndASafeLastVerso testFourStudioCoversOpenTheBoundCollectionReader \
        testHighlightedBookPreviewTurnRotateAndColdReturn testPaletteAndPremiumPreviewReturnToFree \
        testFinishedPrintOpensInBookshelfAndExhibitionPreview testBrushColorRoundTripRemembersShadeWithoutChangingHistory \
        testThemesGridCollectionsAndLastPageClearTheDock testTodayUsesOneContinueRouteAfterDrawing \
        testSearchDockFollowsKeyboardAndBroadensFlowerResults testSearchFocusAndCloseRestoreScrolledHome \
        testGalleryDockHasDistinctMonochromeSymbolsForBothStates testReturningHomeKeepsContinueAboveCarousel \
        testSearchSurvivesDrawingAndReturnsToTheOriginalSection testSearchMorphKeepsDockSelectionAndCancelsLateFocus \
        testHomeArtworkChangesTheGlassUnderTheDock testGlassHeadersStayOverAllFourScrollViews \
        testGalleryDockSelectionAndReselection testPinnedSettingsAndInlineLevels testSettingsFixedModePaletteAndLandscape \
        testLargestTextDockAndFreshStudio testAppearancePreviewColorsAcrossSchemes \
        testDragFromAdjustAndColorDismissesAndDrawsOnce testTrayTapOnlyClosesOnExposedCanvasAndLeavesHistoryAlone \
        testFirstStrokeThroughTrayKeepsOriginalContactPressureRegionAndPose \
        testStarterColorsAreNotPersonalProgressAndUndoKeepsResume \
        testSimulatedUnlocksSkipFailInterruptCompleteAndRelaunch; do
        if ! grep -Ei "$test.*passed" "$work/$kind.log" >/dev/null; then
            echo "$kind has no recorded pass for $test. Inspect its .xcresult report." >&2
            failed=1
        fi
    done
    for test in testCompositeMatchesCPUAfterDirtyUploadEraseAndUndo testUprightFitRotationZoomAndEdgeToEdgeFill \
        testVectorPrintAndThemedDeskMatchCPU; do
        if grep -Ei "$test.*skipped" "$work/$kind.log" >/dev/null; then
            echo "$kind skipped $test. Metal validation is outstanding." >&2
            failed=1
        elif ! grep -Ei "$test.*passed" "$work/$kind.log" >/dev/null; then
            echo "$kind is missing a Metal result for $test." >&2
            failed=1
        fi
    done
done < "$work/targets.tsv"
echo "Review the .xcresult reports in $work"
if [ "$phone" = 0 ]; then echo "iOS 26+ iPhone dock check outstanding." >&2; fi
if [ "$legacy" = 0 ]; then echo "iOS 17–18 iPhone fallback check outstanding." >&2; fi
if [ "$pad" = 0 ] || [ $((phone + legacy)) = 0 ]; then
    echo "The full check needs an available iPhone and iPad Simulator running iOS 17 or later." >&2
    exit 2
fi
exit "$failed"
