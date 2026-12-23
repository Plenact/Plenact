#!/bin/bash
# Run with bash Test/BugFixes/DayDividerTap.sh /path/to/Debug-iphonesimulator/Plenact.app
# Requires Xcode and an installed iPhone simulator runtime. Uses a new device for every run.
set -euo pipefail
app=${1:?Pass the path to a simulator build of Plenact.app}
test -d "$app" || { echo "Missing app at $app" >&2; exit 1; }
work=$(mktemp -d "${TMPDIR:-/tmp}/PlenactDayTap.XXXXXXXX")
mkdir "$work/DayTap.xcodeproj"
# A standalone UI target lets XCTest send a real tap without changing the app's test host.
cat > "$work/DayTap.xcodeproj/project.pbxproj" <<'PROJECT'
{archiveVersion=1;objectVersion=56;objects={
A={isa=PBXProject;buildConfigurationList=B;compatibilityVersion="Xcode 14.0";mainGroup=C;targets=(D,);};
B={isa=XCConfigurationList;buildConfigurations=(E,);defaultConfigurationName=Debug;};
C={isa=PBXGroup;children=(F,G,);sourceTree="<group>";};
D={isa=PBXNativeTarget;name=DayTap;buildConfigurationList=H;buildPhases=(I,);buildRules=();dependencies=();productName=DayTap;productReference=G;productType="com.apple.product-type.bundle.ui-testing";};
E={isa=XCBuildConfiguration;name=Debug;buildSettings={SDKROOT=iphoneos;ALWAYS_SEARCH_USER_PATHS=NO;IPHONEOS_DEPLOYMENT_TARGET=17.0;SWIFT_VERSION=5.0;};};
F={isa=PBXFileReference;lastKnownFileType=sourcecode.swift;path=Test.swift;sourceTree="<group>";};
G={isa=PBXFileReference;explicitFileType=wrapper.cfbundle;path=DayTap.xctest;sourceTree=BUILT_PRODUCTS_DIR;};
H={isa=XCConfigurationList;buildConfigurations=(J,);defaultConfigurationName=Debug;};
I={isa=PBXSourcesBuildPhase;files=(K,);};
J={isa=XCBuildConfiguration;name=Debug;buildSettings={GENERATE_INFOPLIST_FILE=YES;PRODUCT_BUNDLE_IDENTIFIER=com.plenact.DayTap;PRODUCT_NAME=DayTap;TARGETED_DEVICE_FAMILY=1;};};
K={isa=PBXBuildFile;fileRef=F;};
};rootObject=A;}
PROJECT
cat > "$work/Test.swift" <<'SWIFT'
import XCTest

final class DayTap: XCTestCase {
    @MainActor
    func testMyWeekDivider() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.plenact.app")
        app.launch()
        let buttons = app.buttons
        func tap(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 10))
            element.tap()
        }
        func button(_ prefix: String) -> XCUIElement {
            buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        }

        tap(buttons["setup.begin"])
        tap(buttons["setup.profile"])
        let name = app.textFields["account.displayName"]
        tap(name)
        name.typeText("Justin Reina")
        tap(buttons["Save"])
        tap(buttons["setup.preferences.save"])
        tap(button("Choose a routine"))
        tap(button("My Week"))
        tap(buttons["Apply"])
        if buttons["Add routine to week"].waitForExistence(timeout: 2) {
            tap(buttons["Add routine to week"])
        }
        tap(buttons["setup.finish"])
        tap(buttons["today.focus.openDay"])

        // Wait for the Day overview to finish scrolling before tapping the first divider.
        let divider = button("Edit section divider")
        XCTAssertTrue(divider.waitForExistence(timeout: 10))
        sleep(4)
        XCTAssertTrue(divider.isHittable)
        // My Week has inactive morning Cards above this divider on workdays.
        if let expand = buttons.matching(NSPredicate(format: "label == %@", "Expand Card preview"))
            .allElementsBoundByIndex.first(where: { $0.isHittable && $0.frame.maxY < divider.frame.minY }) {
            let originalY = divider.frame.minY
            expand.tap()
            let fold = button("Collapse Card preview")
            XCTAssertTrue(fold.waitForExistence(timeout: 3))
            sleep(1)
            XCTAssertGreaterThan(divider.frame.minY, originalY)
            fold.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.25)).tap()
            sleep(1)
            XCTAssertFalse(fold.exists)
            XCTAssertEqual(divider.frame.minY, originalY, accuracy: 2)
        }
        divider.tap()
        XCTAssertTrue(app.switches["divider.sectionHeader"].waitForExistence(timeout: 5))
    }
}
SWIFT
device=$(xcrun simctl create PlenactDayTap com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max "${RUNTIME:-com.apple.CoreSimulator.SimRuntime.iOS-27-0}")
trap 'xcrun simctl shutdown "$device" || true; xcrun simctl delete "$device"' EXIT
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
xcodebuild test -project "$work/DayTap.xcodeproj" -scheme DayTap \
    -destination "id=$device" -parallel-testing-enabled NO
