import XCTest
final class CameraFlowTests: XCTestCase {
    func testZoomStopsDialPinchAndCapture() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        let focal = app.buttons["focal-dial"]
        guard focal.waitForExistence(timeout: 10) else { return XCTFail("Missing compact focal control") }
        XCTAssertFalse(app.staticTexts["长按微调"].exists)
        let start = focal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.5, thenDragTo: start.withOffset(CGVector(dx: 64, dy: 0)))
        XCTAssertTrue(focal.waitForExistence(timeout: 5))
        XCTAssertNotEqual(focal.value as? String, "24 mm")
        XCTAssertFalse(app.buttons["28 mm"].exists)
        let beforePinch = focal.value as? String
        app.images["胶卷取景"].pinch(withScale: 2.4, velocity: 2)
        XCTAssertNotEqual(focal.value as? String, beforePinch)
        app.buttons["拍照"].tap()
        waitForReview(in: app)
        XCTAssertEqual(rollStatus(in: app).value as? String, "Portra 400，下一张 02")
        openCapturedPhoto(in: app)
        app.sliders["重新印相"].adjust(toNormalizedSliderPosition: 0.9)
        app.buttons["应用印相"].tap()
        XCTAssertTrue(app.buttons["分享成片"].waitForExistence(timeout: 5))
    }

    func testClassicFocalsAndExposureDrawerKeepTheViewfinderLarge() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        let preview = app.images["胶卷取景"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(preview.frame.width, app.frame.width * 0.96)
        XCTAssertEqual(preview.frame.width / preview.frame.height, 2.0 / 3, accuracy: 0.02)
        let aperture = preview.frame
        let exposure = app.buttons["胶片曝光"]
        XCTAssertFalse(app.sliders["曝光"].exists)
        exposure.tap()
        let slider = app.sliders["曝光"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.75)
        XCTAssertEqual(preview.frame, aperture)
        exposure.tap()
        XCTAssertFalse(slider.exists)
        let dial = app.buttons["focal-dial"]
        guard dial.waitForExistence(timeout: 5) else { return XCTFail("Missing compact focal control") }
        XCTAssertFalse(app.buttons["28 mm"].exists)
        XCTAssertFalse(app.buttons["焦段"].exists)
        let collapsed = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        collapsed.name = "Viewfinder with compact roll and focus readouts"
        collapsed.lifetime = .keepAlways
        add(collapsed)
        for mm in [28, 35, 50, 85] {
            dial.tap()
            let choice = app.buttons["\(mm) mm"]
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            if mm == 50 {
                XCTAssertTrue(app.buttons["35 mm"].isSelected)
                let expanded = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                expanded.name = "Expanded focal dial"
                expanded.lifetime = .keepAlways
                add(expanded)
            }
            choice.tap()
            XCTAssertTrue(dial.waitForExistence(timeout: 5))
            XCTAssertFalse(choice.exists)
            XCTAssertEqual(dial.value as? String, "\(mm) mm")
        }
        dial.tap()
        app.buttons["收起焦段拨盘"].tap()
        XCTAssertEqual(dial.value as? String, "85 mm")
        app.buttons["拍照"].tap()
        openCapturedPhoto(in: app)
        app.sliders["重新印相"].adjust(toNormalizedSliderPosition: 0.8)
        app.buttons["应用印相"].tap()
        XCTAssertTrue(app.buttons["分享成片"].waitForExistence(timeout: 5))
    }

    func testRollSurvivesRelaunchAndNewRollHasItsOwnStrip() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        app.buttons["选择滤镜"].tap()
        app.buttons["Gold 200"].tap()
        app.buttons["拍照"].tap()
        waitForReview(in: app)
        app.terminate()
        app.launch()
        XCTAssertEqual(rollStatus(in: app).value as? String, "Gold 200，下一张 02")
        app.buttons["拍照"].tap()
        waitForReview(in: app)
        app.buttons["选择滤镜"].tap()
        let newRoll = app.buttons["装入同款新卷"]
        XCTAssertEqual(newRoll.value as? String, "下一张 03")
        newRoll.tap()
        XCTAssertEqual(rollStatus(in: app).value as? String, "Gold 200，下一张 01")
        app.buttons["拍照"].tap()
        waitForReview(in: app)
        app.buttons["观片台"].tap()
        let frames = app.buttons.matching(identifier: "film-photo")
        XCTAssertEqual(frames.count, 3)
        XCTAssertEqual(frames.element(boundBy: 1).frame.midY, frames.element(boundBy: 2).frame.midY, accuracy: 2)
        XCTAssertGreaterThan(frames.element(boundBy: 1).frame.midY, frames.element(boundBy: 0).frame.midY + 40)
        frames.element(boundBy: 0).tap()
        XCTAssertTrue(app.images["胶片成片"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["上一张胶片"].exists)
        XCTAssertFalse(app.buttons["下一张胶片"].exists)
        app.buttons["返回观片台"].tap()
        frames.element(boundBy: 1).press(forDuration: 1.0)
        app.buttons["分享接触印样"].tap()
        app.buttons["保留片边"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10) || app.buttons["Copy"].exists)
    }

    func testBundledFilmCanBeSelectedAndCaptured() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample"]
        app.launch()
        XCTAssertTrue(app.buttons["选择滤镜"].waitForExistence(timeout: 10))
        app.buttons["选择滤镜"].tap()
        XCTAssertTrue(app.buttons["Pro 400H"].waitForExistence(timeout: 5))
        app.buttons["Pro 400H"].tap()
        app.buttons["拍照"].tap()
        openCapturedPhoto(in: app)
    }
    func testPortraitViewfinderAndControlsStayUprightWhenPhoneTurns() {
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["--sample"]
        app.launch()
        let preview = app.images["胶卷取景"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertEqual(preview.frame.width / preview.frame.height, 2.0 / 3, accuracy: 0.02)
        XCTAssertGreaterThan(preview.frame.height, app.frame.height * 0.5)
        XCTAssertFalse(app.staticTexts["135"].exists)
        verifyZoomDock(in: app, over: preview)
        let portrait = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        portrait.name = "Portrait viewfinder with aligned zoom dock"
        portrait.lifetime = .keepAlways
        add(portrait)
        let shutter = app.buttons["拍照"]
        let roll = rollStatus(in: app)
        XCTAssertEqual(roll.frame.midX, shutter.frame.midX, accuracy: 1)
        XCTAssertGreaterThanOrEqual(roll.frame.minY, preview.frame.minY)
        XCTAssertLessThan(roll.frame.maxY - preview.frame.minY, 54)
        XCTAssertGreaterThanOrEqual(shutter.frame.minY - preview.frame.maxY, 8)
        let originalShutter = shutter.frame
        let originalPreview = preview.frame
        for orientation in [UIDeviceOrientation.landscapeRight, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            verifyZoomDock(in: app, over: preview)
            XCTAssertGreaterThan(app.frame.height, app.frame.width)
            XCTAssertEqual(shutter.frame.midX, originalShutter.midX, accuracy: 2)
            XCTAssertEqual(shutter.frame.midY, originalShutter.midY, accuracy: 2)
            XCTAssertEqual(preview.frame.width, originalPreview.width, accuracy: 2)
            XCTAssertEqual(preview.frame.height, originalPreview.height, accuracy: 2)
        }
        app.buttons["拍照"].tap()
        openCapturedPhoto(in: app)
        let photo = app.images["胶片成片"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(photo.frame.height, photo.frame.width)
        let developed = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        developed.name = "Portrait capture on the light table"
        developed.lifetime = .keepAlways
        add(developed)
    }

    private func verifyZoomDock(in app: XCUIApplication, over preview: XCUIElement,
                                file: StaticString = #filePath, line: UInt = #line) {
        let centerStop = app.buttons["focal-dial"]
        XCTAssertTrue(centerStop.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(centerStop.frame.midX, preview.frame.midX, accuracy: 2, file: file, line: line)
        let bottomInset = preview.frame.maxY - centerStop.frame.maxY
        XCTAssertGreaterThanOrEqual(bottomInset, 0, file: file, line: line)
        XCTAssertLessThanOrEqual(bottomInset, 32, "Zoom should float near the bottom edge", file: file, line: line)
    }
    func test120FormatsCanBeSelectedAndCaptured() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample"]
        app.launch()
        XCTAssertTrue(app.buttons["camera-settings"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["画幅"].exists)
        let preview = app.images["胶卷取景"]
        for (format, ratio) in [("645", 3.0 / 4), ("66", 1), ("67", 6.0 / 7)] {
            selectFormat(format, in: app)
            let matches = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let frame = preview.frame
                return frame.height > 0 && abs(frame.width / frame.height - ratio) < 0.02
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 5), .completed)
            XCTAssertFalse(app.staticTexts[format].exists)
            XCTAssertEqual(rollStatus(in: app).frame.midX, app.buttons["拍照"].frame.midX, accuracy: 1)
        }
        app.buttons["拍照"].tap()
        openCapturedPhoto(in: app)
        app.buttons["返回观片台"].tap()
        app.buttons["继续拍摄"].tap()
        selectFormat("135", in: app)
        XCTAssertFalse(app.staticTexts["135"].exists)
    }
    func testMinimalCameraSelectsFilmInDismissibleSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample"]
        app.launch()
        let filters = app.buttons["选择滤镜"]
        XCTAssertTrue(filters.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["换卷"].exists)
        XCTAssertTrue(rollStatus(in: app).exists)
        XCTAssertTrue(app.buttons["胶片曝光"].exists)
        XCTAssertFalse(app.sliders["曝光"].exists)
        XCTAssertFalse(app.sliders["印相曝光"].exists)
        XCTAssertFalse(app.buttons["Gold 200"].exists)
        XCTAssertFalse(app.buttons["胶卷片边"].exists)
        filters.tap()
        XCTAssertTrue(app.navigationBars["胶片滤镜"].waitForExistence(timeout: 5))
        app.buttons["Pro 400H"].tap()
        XCTAssertTrue(filters.waitForExistence(timeout: 5))
        XCTAssertEqual(filters.value as? String, "Pro 400H")
        filters.tap()
        XCTAssertTrue(app.buttons["Gold 200"].waitForExistence(timeout: 5))
        let picker = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picker.name = "Film selection sheet"
        picker.lifetime = .keepAlways
        add(picker)
        app.buttons["Gold 200"].tap()
        XCTAssertTrue(app.buttons["拍照"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Gold 200"].exists)
        XCTAssertEqual(rollStatus(in: app).value as? String, "Gold 200，下一张 01")
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Minimal camera with collapsed film selector"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["拍照"].tap()
        openCapturedPhoto(in: app)
        XCTAssertTrue(app.sliders["重新印相"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["印相 +0.0 EV"].exists)
    }
    func testSampleCaptureAndShareEntry() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample"]
        app.launch()
        XCTAssertTrue(app.staticTexts["样张验证模式"].waitForExistence(timeout: 10))
        app.buttons["拍照"].tap()
        waitForReview(in: app)
        XCTAssertFalse(app.buttons["分享成片"].exists)
        app.buttons["拍照"].tap()
        openCapturedPhoto(in: app)
        XCTAssertTrue(app.buttons["删除照片"].waitForExistence(timeout: 5))
        app.buttons["分享成片"].tap()
        XCTAssertTrue(app.buttons["保留片边"].waitForExistence(timeout: 5))
        app.buttons["仅画面"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 5) || app.buttons["拷贝"].exists || app.buttons["Copy"].exists)
    }

    func testLightTableRestoresPhotosAfterRelaunchAndCanReprintAndDelete() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        app.buttons["拍照"].tap()
        waitForReview(in: app)
        app.terminate()
        app.launch()
        openCapturedPhoto(in: app)
        let beforePrint = app.images["胶片成片"].screenshot().pngRepresentation
        app.sliders["重新印相"].adjust(toNormalizedSliderPosition: 1.0)
        XCTAssertTrue(app.staticTexts["印相预览 +1.0 EV"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["印相 +0.0 EV"].exists)
        XCTAssertNotEqual(beforePrint, app.images["胶片成片"].screenshot().pngRepresentation)
        app.sliders["重新印相"].adjust(toNormalizedSliderPosition: 0.0)
        app.sliders["重新印相"].adjust(toNormalizedSliderPosition: 1.0)
        XCTAssertTrue(app.staticTexts["印相预览 +1.0 EV"].waitForExistence(timeout: 10))
        app.buttons["应用印相"].tap()
        XCTAssertTrue(app.staticTexts["印相 +1.0 EV"].waitForExistence(timeout: 10))
        app.buttons["删除照片"].tap()
        app.alerts.buttons["删除"].tap()
        XCTAssertTrue(app.staticTexts["还没有胶片"].waitForExistence(timeout: 10))
    }

    func testLightTableOverviewHidesCameraControlsAndPhotoMetadata() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        app.buttons["拍照"].tap()
        waitForReview(in: app)
        app.buttons["观片台"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "film-photo").firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.sliders["曝光"].exists)
        XCTAssertFalse(app.sliders["印相曝光"].exists)
        XCTAssertFalse(app.buttons["拍照"].exists)
        XCTAssertFalse(app.staticTexts["Portra 400"].exists)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Minimal light table overview"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["继续拍摄"].tap()
        XCTAssertTrue(app.buttons["拍照"].waitForExistence(timeout: 10))
    }

    func testMediumFormatRollJoinsOneStripAtOverviewZoom() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        selectFormat("66", in: app)
        for count in 1...3 {
            app.buttons["拍照"].tap()
            let saved = XCTNSPredicateExpectation(predicate: NSPredicate(
                format: "value == %@ AND enabled == true", "\(count) 张"), object: app.buttons["观片台"])
            XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 10), .completed)
        }
        app.buttons["观片台"].tap()
        let frames = app.buttons.matching(identifier: "film-photo")
        let first = frames.element(boundBy: 0), second = frames.element(boundBy: 1), third = frames.element(boundBy: 2)
        XCTAssertTrue(third.waitForExistence(timeout: 5))
        XCTAssertEqual(first.frame.midY, second.frame.midY, accuracy: 2)
        XCTAssertGreaterThan(third.frame.midY, second.frame.midY + 20)
        first.pinch(withScale: 0.5, velocity: -1)
        let joined = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(first.frame.midY - third.frame.midY) < 2 && third.frame.minX > first.frame.minX
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [joined], timeout: 5), .completed)
        XCTAssertTrue(third.isHittable)
        third.tap()
        XCTAssertTrue(app.images["胶片成片"].waitForExistence(timeout: 5))
        app.buttons["返回观片台"].tap()
        app.buttons["继续拍摄"].tap()
        selectFormat("135", in: app)
    }

    func testFilmStripsWrapAndScrollVerticallyWithoutLosingPosition() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        var count = 0
        for (format, shots) in [("135", 4), ("645", 1), ("66", 1), ("67", 1)] {
            selectFormat(format, in: app)
            for _ in 0..<shots {
                app.buttons["拍照"].tap()
                count += 1
                let saved = XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "value == %@ AND enabled == true", "\(count) 张"),
                    object: app.buttons["观片台"])
                XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 10), .completed)
            }
        }
        app.buttons["观片台"].tap()
        let table = app.scrollViews["film-table"]
        XCTAssertTrue(table.waitForExistence(timeout: 5))
        let first = app.buttons.matching(identifier: "film-photo").firstMatch
        let origin = first.frame.origin
        let frames = app.buttons.matching(identifier: "film-photo")
        XCTAssertTrue((first.value as? String)?.hasPrefix("sixSeven:") == true)
        let roll135 = frames.matching(NSPredicate(format: "value BEGINSWITH %@", "film135:"))
        XCTAssertGreaterThan(roll135.element(boundBy: 3).frame.minY, roll135.firstMatch.frame.minY + 40)
        XCTAssertEqual(roll135.element(boundBy: 3).frame.minX, roll135.firstMatch.frame.minX, accuracy: 2)
        table.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: table.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7)))
        XCTAssertEqual(first.frame.minX, origin.x, accuracy: 2)
        XCTAssertEqual(first.frame.minY, origin.y, accuracy: 2)
        let fullTable = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        fullTable.name = "Joined 135 frames and medium-format strips"
        fullTable.lifetime = .keepAlways
        add(fullTable)
        table.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.8))
            .press(forDuration: 0.1, thenDragTo: table.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3)))
        XCTAssertEqual(first.frame.minX, origin.x, accuracy: 2)
        XCTAssertLessThan(first.frame.minY, origin.y - 20)
        let overview = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        overview.name = "Wrapped film strips after vertical scrolling"
        overview.lifetime = .keepAlways
        add(overview)
        guard let selected = app.buttons.matching(identifier: "film-photo").allElementsBoundByIndex.first(where: {
                  $0.isHittable && table.frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
                      && $0.frame.midY > table.frame.minY + 140
              }),
              let identity = selected.value as? String else {
            return XCTFail("A frame on the panned light table should be selectable")
        }
        let position = selected.frame.origin
        selected.tap()
        XCTAssertTrue(app.buttons["分享成片"].waitForExistence(timeout: 10))
        let magnified = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        magnified.name = "Magnified frame on the light table"
        magnified.lifetime = .keepAlways
        add(magnified)
        app.buttons["返回观片台"].tap()
        let restored = app.buttons.matching(NSPredicate(format: "value == %@", identity)).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 5))
        XCTAssertEqual(restored.frame.minX, position.x, accuracy: 2)
        XCTAssertEqual(restored.frame.minY, position.y, accuracy: 2)
        app.buttons["继续拍摄"].tap()
        selectFormat("135", in: app)
    }

    func testLoupeUsesButtonsToAdvanceWithinTheSameRoll() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        selectFormat("135", in: app)
        for count in 1...3 {
            app.buttons["拍照"].tap()
            let saved = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@ AND enabled == true", "\(count) 张"),
                object: app.buttons["观片台"])
            XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 10), .completed)
        }
        app.buttons["观片台"].tap()
        let frames = app.buttons.matching(identifier: "film-photo")
        XCTAssertTrue(frames.element(boundBy: 1).waitForExistence(timeout: 5))
        let identities = frames.allElementsBoundByIndex.map { ($0.value as! String).components(separatedBy: ":").last! }
        frames.element(boundBy: 1).tap()
        let focused = app.images["胶片成片"]
        XCTAssertTrue(focused.waitForExistence(timeout: 5))
        XCTAssertEqual(focused.value as? String, identities[1])
        let nextButton = app.buttons["下一张胶片"]
        let previousButton = app.buttons["上一张胶片"]
        XCTAssertTrue(nextButton.isHittable)
        XCTAssertTrue(previousButton.isHittable)
        focused.swipeLeft()
        XCTAssertEqual(focused.value as? String, identities[1])
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Loupe with previous and next film frames"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.sliders["重新印相"].adjust(toNormalizedSliderPosition: 1)
        XCTAssertTrue(app.staticTexts["印相预览 +1.0 EV"].waitForExistence(timeout: 10))
        nextButton.tap()
        let next = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", identities[2]), object: focused)
        XCTAssertEqual(XCTWaiter.wait(for: [next], timeout: 5), .completed)
        XCTAssertTrue(app.staticTexts["印相 +0.0 EV"].exists)
        XCTAssertTrue(app.staticTexts["印相预览 +0.0 EV"].waitForExistence(timeout: 10))
        XCTAssertFalse(nextButton.exists)
        previousButton.tap()
        let previous = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", identities[1]), object: focused)
        XCTAssertEqual(XCTWaiter.wait(for: [previous], timeout: 5), .completed)
        app.buttons["删除照片"].tap()
        app.alerts.buttons["删除"].tap()
        let afterDeletion = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", identities[2]), object: focused)
        XCTAssertEqual(XCTWaiter.wait(for: [afterDeletion], timeout: 5), .completed)
        previousButton.tap()
        let first = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", identities[0]), object: focused)
        XCTAssertEqual(XCTWaiter.wait(for: [first], timeout: 5), .completed)
        app.buttons["返回观片台"].tap()
        XCTAssertTrue(app.scrollViews["film-table"].waitForExistence(timeout: 5))
    }

    func testLightTablePinchesAndKeepsZoomWhenLoupeCloses() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        selectFormat("135", in: app)
        for count in 1...3 {
            app.buttons["拍照"].tap()
            let saved = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@ AND enabled == true", "\(count) 张"),
                object: app.buttons["观片台"])
            XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 10), .completed)
        }
        app.buttons["观片台"].tap()
        let table = app.scrollViews["film-table"]
        XCTAssertTrue(table.waitForExistence(timeout: 5))
        let frame = app.buttons.matching(identifier: "film-photo").element(boundBy: 1)
        let original = frame.frame
        frame.pinch(withScale: 1.8, velocity: 1)
        XCTAssertGreaterThan(frame.frame.width, original.width * 1.4)
        XCTAssertFalse(app.images["胶片成片"].exists, "Pinching must not trigger a frame tap")
        let zoomedX = frame.frame.minX
        table.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: table.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7)))
        XCTAssertEqual(frame.frame.minX, zoomedX, accuracy: 2)
        let enlarged = frame.frame
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Pinched film table"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        frame.tap()
        XCTAssertTrue(app.images["胶片成片"].waitForExistence(timeout: 5))
        app.buttons["返回观片台"].tap()
        XCTAssertTrue(app.images["胶片成片"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(table.waitForExistence(timeout: 5))
        XCTAssertEqual(frame.frame.width, enlarged.width, accuracy: 2)
        XCTAssertEqual(frame.frame.minX, enlarged.minX, accuracy: 2)
        XCTAssertEqual(frame.frame.minY, enlarged.minY, accuracy: 2)
        frame.pinch(withScale: 0.6, velocity: -1)
        XCTAssertLessThan(frame.frame.width, enlarged.width * 0.85)
        XCTAssertGreaterThanOrEqual(frame.frame.width, original.width * 0.5 - 2)
    }

    func testContinuousPrintExposurePreviewsAndPersistsIntermediateValue() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample", "--album-id", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["拍照"].waitForExistence(timeout: 10))
        app.buttons["拍照"].tap()
        openCapturedPhoto(in: app)
        let slider = app.sliders["重新印相"]
        slider.adjust(toNormalizedSliderPosition: 0.65)
        guard let value = slider.value as? String,
              let ev = Double(value.replacingOccurrences(of: " EV", with: "")) else {
            return XCTFail("Print slider must expose its actual EV")
        }
        XCTAssertGreaterThan(ev, 0)
        XCTAssertLessThan(ev, 1)
        XCTAssertNotEqual(ev * 2, (ev * 2).rounded(), "Exposure must no longer snap to half stops")
        let label = String(format: "%+.1f", ev)
        XCTAssertTrue(app.staticTexts["印相预览 \(label) EV"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["印相 +0.0 EV"].exists)
        app.buttons["应用印相"].tap()
        XCTAssertTrue(app.staticTexts["印相 \(label) EV"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        openCapturedPhoto(in: app)
        XCTAssertTrue(app.staticTexts["印相 \(label) EV"].waitForExistence(timeout: 10))
    }

    func testCameraAndTableSwitchStayAtTheSameLocation() {
        let app = XCUIApplication()
        app.launchArguments = ["--sample"]
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let open = app.buttons["观片台"]
            XCTAssertTrue(open.waitForExistence(timeout: 10))
            for _ in 0..<2 {
                let origin = open.frame
                open.tap()
                let close = app.buttons["继续拍摄"]
                XCTAssertTrue(close.waitForExistence(timeout: 5))
                XCTAssertEqual(close.frame.midX, origin.midX, accuracy: 2)
                XCTAssertEqual(close.frame.midY, origin.midY, accuracy: 2)
                close.tap()
                XCTAssertTrue(open.waitForExistence(timeout: 5))
            }
        }
    }

    private func selectFormat(_ format: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let settings = app.buttons["camera-settings"]
        guard settings.waitForExistence(timeout: 5) else { return XCTFail("Settings button missing", file: file, line: line) }
        settings.tap()
        let formatRow = app.buttons["settings-film-format"]
        guard formatRow.waitForExistence(timeout: 5) else { return XCTFail("Format must be in settings", file: file, line: line) }
        XCTAssertFalse(app.buttons[format].exists, "Format choices stay inside the submenu", file: file, line: line)
        formatRow.tap()
        let choice = app.buttons[format]
        guard choice.waitForExistence(timeout: 5) else { return XCTFail("Missing format \(format)", file: file, line: line) }
        choice.tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 5), file: file, line: line)
    }

    private func rollStatus(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "roll-status").firstMatch
    }

    private func waitForReview(in app: XCUIApplication) {
        let review = app.buttons["观片台"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true AND value != %@", "0 张"), object: review)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    }

    private func openCapturedPhoto(in app: XCUIApplication) {
        waitForReview(in: app)
        XCTAssertFalse(app.buttons["分享成片"].exists)
        app.buttons["观片台"].tap()
        let tile = app.buttons.matching(identifier: "film-photo").firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        tile.tap()
        XCTAssertTrue(app.buttons["分享成片"].waitForExistence(timeout: 10))
    }
}
