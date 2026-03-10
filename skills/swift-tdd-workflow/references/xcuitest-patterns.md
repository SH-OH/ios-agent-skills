# XCUITest Patterns Reference

End-to-end testing patterns for iOS using XCUITest. XCUITest uses the XCTest framework and CANNOT be mixed with Swift Testing in the same target.

## Project Structure

```
MyAppUITests/
├── Screens/                    # Screen Objects (Page Objects)
│   ├── BaseScreen.swift
│   ├── LoginScreen.swift
│   ├── HomeScreen.swift
│   ├── ProfileScreen.swift
│   └── SettingsScreen.swift
├── Tests/                      # Test classes by feature
│   ├── Authentication/
│   │   ├── LoginUITests.swift
│   │   ├── LogoutUITests.swift
│   │   └── RegistrationUITests.swift
│   ├── Home/
│   │   ├── HomeUITests.swift
│   │   └── NavigationUITests.swift
│   └── Purchase/
│       ├── IAPUITests.swift
│       └── SubscriptionUITests.swift
├── Helpers/
│   ├── TestData.swift
│   ├── XCUIElement+Extensions.swift
│   └── LaunchEnvironment.swift
├── Resources/
│   └── TestAssets/
└── TestPlans/
    ├── E2ETestPlan.xctestplan
    ├── SmokeTestPlan.xctestplan
    └── RegressionTestPlan.xctestplan
```

## Screen Object Pattern

### BaseScreen Protocol

```swift
import XCTest

protocol Screen {
    var app: XCUIApplication { get }
    @discardableResult
    func verify() -> Self
}

extension Screen {
    func waitForElement(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        element.waitForExistence(timeout: timeout)
    }

    func takeScreenshot(name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        XCTContext.runActivity(named: "Screenshot: \(name)") { activity in
            activity.add(attachment)
        }
    }
}
```

### LoginScreen

```swift
import XCTest

struct LoginScreen: Screen {
    let app: XCUIApplication

    // MARK: - Elements
    private var emailTextField: XCUIElement {
        app.textFields["login_email_field"]
    }

    private var passwordTextField: XCUIElement {
        app.secureTextFields["login_password_field"]
    }

    private var loginButton: XCUIElement {
        app.buttons["login_submit_button"]
    }

    private var errorLabel: XCUIElement {
        app.staticTexts["login_error_label"]
    }

    private var forgotPasswordButton: XCUIElement {
        app.buttons["login_forgot_password_button"]
    }

    private var biometricButton: XCUIElement {
        app.buttons["login_biometric_button"]
    }

    // MARK: - Screen Verification
    @discardableResult
    func verify() -> Self {
        XCTAssertTrue(
            waitForElement(emailTextField),
            "Login screen should be visible"
        )
        return self
    }

    // MARK: - Actions
    func enterEmail(_ email: String) -> Self {
        emailTextField.tap()
        emailTextField.clearAndTypeText(email)
        return self
    }

    func enterPassword(_ password: String) -> Self {
        passwordTextField.tap()
        passwordTextField.clearAndTypeText(password)
        return self
    }

    func tapLogin() -> HomeScreen {
        loginButton.tap()
        return HomeScreen(app: app).verify()
    }

    func tapLoginExpectingError() -> Self {
        loginButton.tap()
        XCTAssertTrue(
            waitForElement(errorLabel),
            "Error message should appear"
        )
        return self
    }

    func login(email: String, password: String) -> HomeScreen {
        return enterEmail(email)
            .enterPassword(password)
            .tapLogin()
    }

    func tapBiometricLogin() {
        biometricButton.tap()
    }

    // MARK: - Assertions
    func assertErrorMessage(_ message: String) -> Self {
        XCTAssertTrue(errorLabel.exists)
        XCTAssertEqual(errorLabel.label, message)
        return self
    }

    func assertLoginButtonEnabled(_ enabled: Bool) -> Self {
        XCTAssertEqual(loginButton.isEnabled, enabled)
        return self
    }
}
```

### HomeScreen

```swift
import XCTest

struct HomeScreen: Screen {
    let app: XCUIApplication

    private var welcomeLabel: XCUIElement {
        app.staticTexts["home_welcome_label"]
    }

    private var profileButton: XCUIElement {
        app.buttons["home_profile_button"]
    }

    private var settingsButton: XCUIElement {
        app.buttons["home_settings_button"]
    }

    private var tabBar: XCUIElement {
        app.tabBars.firstMatch
    }

    @discardableResult
    func verify() -> Self {
        XCTAssertTrue(
            waitForElement(welcomeLabel),
            "Home screen should be visible"
        )
        return self
    }

    func tapProfile() -> ProfileScreen {
        profileButton.tap()
        return ProfileScreen(app: app).verify()
    }

    func tapSettings() -> SettingsScreen {
        settingsButton.tap()
        return SettingsScreen(app: app).verify()
    }

    func assertWelcomeMessage(_ name: String) -> Self {
        XCTAssertTrue(welcomeLabel.label.contains(name))
        return self
    }
}
```

## XCUIElement Extensions

```swift
import XCTest

extension XCUIElement {
    /// Clear existing text and type new text
    func clearAndTypeText(_ text: String) {
        guard let currentValue = value as? String, !currentValue.isEmpty else {
            tap()
            typeText(text)
            return
        }

        tap()

        // Triple tap to select all text
        let selectAllCoordinate = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        selectAllCoordinate.tap(withNumberOfTaps: 3, numberOfTouches: 1)

        _ = XCTWaiter.wait(for: [XCTestExpectation()], timeout: 0.3)

        // Type replacement text (selected text will be replaced)
        typeText(text)
    }

    /// Clear text using keyboard delete
    func clearText() {
        guard let currentValue = value as? String, !currentValue.isEmpty else { return }
        tap()
        let deleteString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: currentValue.count)
        typeText(deleteString)
    }

    /// Wait for element to disappear
    func waitForNonExistence(timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "exists == false")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        return result == .completed
    }

    /// Wait for element to be hittable
    func waitForHittable(timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "isHittable == true")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        return result == .completed
    }

    /// Scroll to element if not visible
    func scrollToElement(in scrollView: XCUIElement, maxScrolls: Int = 10) {
        var scrollCount = 0
        while !isHittable && scrollCount < maxScrolls {
            scrollView.swipeUp()
            scrollCount += 1
        }
    }
}
```

## UI Interruption Handling

```swift
final class BaseUITestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()

        // Handle system alerts (permissions, notifications)
        addUIInterruptionMonitor(withDescription: "System Alert") { alert in
            if alert.buttons["Allow"].exists {
                alert.buttons["Allow"].tap()
                return true
            }
            if alert.buttons["Don't Allow"].exists {
                alert.buttons["Don't Allow"].tap()
                return true
            }
            if alert.buttons["OK"].exists {
                alert.buttons["OK"].tap()
                return true
            }
            return false
        }

        app.launch()
    }

    /// Trigger the interruption monitor
    func handleSystemAlert() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
}

// Usage in test
func testFeature_requestsNotificationPermission() throws {
    homeScreen.tapEnableNotifications()
    handleSystemAlert()
    homeScreen.assertNotificationsEnabled(true)
}
```

## Flaky Test Management

### Identifying Flaky Tests

```bash
# Run test multiple times to check stability
for i in {1..10}; do
  xcodebuild test \
    -scheme MyApp \
    -destination 'platform=iOS Simulator,name=iPhone 16' \
    -only-testing:MyAppUITests/LoginUITests/testLogin_withValidCredentials \
    2>&1 | tee "run_$i.log"
done

# Use xcodebuild retry feature (Xcode 13+)
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -retry-tests-on-failure \
  -test-iterations 3
```

### Quarantine Pattern

```swift
func testFlaky_complexAnimation() throws {
    try XCTSkipIf(
        ProcessInfo.processInfo.environment["CI"] != nil,
        "Flaky test - Issue #123"
    )
    // Test code here...
}
```

### Common Flakiness Causes and Fixes

**Timing Issues:**
```swift
// FLAKY
app.buttons["submit"].tap()

// STABLE
let submitButton = app.buttons["submit"]
XCTAssertTrue(submitButton.waitForExistence(timeout: 5))
submitButton.tap()
```

**Animation Timing:**
```swift
// Disable animations in launch arguments
app.launchArguments += ["-UITesting"]
app.launchEnvironment["UITEST_DISABLE_ANIMATIONS"] = "1"

// In app code:
#if DEBUG
if ProcessInfo.processInfo.environment["UITEST_DISABLE_ANIMATIONS"] == "1" {
    UIView.setAnimationsEnabled(false)
}
#endif
```

**Network Timing:**
```swift
// FLAKY
Thread.sleep(forTimeInterval: 3)

// STABLE - wait for specific UI state
let loadingIndicator = app.activityIndicators["loading"]
XCTAssertTrue(loadingIndicator.waitForNonExistence(timeout: 10))
let content = app.staticTexts["content_loaded"]
XCTAssertTrue(content.waitForExistence(timeout: 5))
```

**Keyboard Issues:**
```swift
// FLAKY - keyboard may cover element
textField.tap()
textField.typeText("test")
submitButton.tap()

// STABLE - dismiss keyboard first
textField.tap()
textField.typeText("test")
app.keyboards.buttons["Return"].tap()
submitButton.tap()
```

## Test Plan Configuration

```json
{
  "configurations": [
    {
      "name": "Default",
      "options": {
        "testRepetitionMode": "retryOnFailure",
        "maximumTestRepetitions": 3,
        "targetForVariableExpansion": {
          "containerPath": "container:MyApp.xcodeproj",
          "identifier": "MyAppUITests",
          "name": "MyAppUITests"
        }
      }
    }
  ],
  "defaultOptions": {
    "codeCoverage": false,
    "testTimeoutsEnabled": true,
    "defaultTestExecutionTimeAllowance": 60,
    "maximumTestExecutionTimeAllowance": 120,
    "environmentVariableEntries": [
      {
        "key": "UITEST_ENABLED",
        "value": "1"
      }
    ],
    "language": "en",
    "region": "US"
  },
  "testTargets": [
    {
      "target": {
        "containerPath": "container:MyApp.xcodeproj",
        "identifier": "MyAppUITests",
        "name": "MyAppUITests"
      },
      "skippedTests": [
        "FlakyTests"
      ]
    }
  ],
  "version": 1
}
```

## CI/CD Integration

### GitHub Actions

```yaml
name: E2E Tests
on: [push, pull_request]

jobs:
  test:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4

      - uses: maxim-lobanov/setup-xcode@v1
        with:
          xcode-version: '16.0'

      - name: Boot Simulator
        run: |
          xcrun simctl boot "iPhone 16" || true
          xcrun simctl bootstatus "iPhone 16" -b

      - name: Run E2E Tests
        run: |
          xcodebuild test \
            -scheme MyApp \
            -destination 'platform=iOS Simulator,name=iPhone 16' \
            -testPlan E2ETestPlan \
            -resultBundlePath TestResults.xcresult \
            -retry-tests-on-failure \
            CODE_SIGNING_ALLOWED=NO \
            2>&1 | xcpretty -r junit --output test-results.xml

      - name: Upload Test Results
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: test-results
          path: |
            TestResults.xcresult
            test-results.xml
          retention-days: 30

      - name: Publish Test Report
        if: always()
        uses: dorny/test-reporter@v1
        with:
          name: XCUITest Results
          path: test-results.xml
          reporter: java-junit
```

### Fastlane Integration

```ruby
# fastlane/Fastfile
lane :e2e_tests do
  scan(
    scheme: "MyApp",
    devices: ["iPhone 16"],
    testplan: "E2ETestPlan",
    result_bundle: true,
    output_directory: "./test_output",
    output_types: "html,junit",
    fail_build: true,
    retry_count: 2
  )
end

lane :screenshots do
  snapshot(
    scheme: "MyAppUITests",
    devices: [
      "iPhone 16 Pro Max",
      "iPhone SE (3rd generation)",
      "iPad Pro (12.9-inch) (6th generation)"
    ],
    languages: ["en-US", "ko-KR", "ja-JP"],
    output_directory: "./screenshots"
  )
end
```

## Performance Testing (XCTMetric)

```swift
import XCTest

final class PerformanceUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func testScrollPerformance() throws {
        let scrollView = app.scrollViews.firstMatch

        let metrics: [XCTMetric] = [
            XCTClockMetric(),
            XCTCPUMetric(),
            XCTMemoryMetric(),
            XCTStorageMetric(),
            XCTOSSignpostMetric.scrollingAndDecelerationMetric
        ]

        measure(metrics: metrics) {
            scrollView.swipeUp()
            scrollView.swipeDown()
        }
    }

    func testAppLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            app.launch()
        }
    }

    func testNavigationPerformance() throws {
        let options = XCTMeasureOptions()
        options.iterationCount = 5

        measure(metrics: [XCTClockMetric()], options: options) {
            app.buttons["home_profile_button"].tap()
            XCTAssertTrue(app.staticTexts["profile_title"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }
}
```

## Accessibility Audit (iOS 17+)

```swift
import XCTest

final class AccessibilityUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    @available(iOS 17.0, *)
    func testAccessibilityAudit_homeScreen() throws {
        LoginScreen(app: app)
            .login(email: "test@example.com", password: "Test123")

        try app.performAccessibilityAudit()
    }

    @available(iOS 17.0, *)
    func testAccessibilityAudit_withCustomRules() throws {
        try app.performAccessibilityAudit(for: [
            .dynamicType,
            .contrast,
            .hitRegion,
            .sufficientElementDescription
        ])
    }

    @available(iOS 17.0, *)
    func testAccessibilityAudit_excludingKnownIssues() throws {
        try app.performAccessibilityAudit { issue in
            // Skip contrast issues for brand logo
            if issue.auditType == .contrast &&
               issue.element?.identifier == "brand_logo" {
                return false
            }
            return true
        }
    }
}
```

## Artifact Management

### Screenshot on Failure

```swift
override func tearDownWithError() throws {
    if let failureCount = testRun?.failureCount, failureCount > 0 {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "Failure-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    app.terminate()
    app = nil
}
```

### Result Bundle Analysis

```bash
# Extract test results
xcrun xcresulttool get --path TestResults.xcresult --format json

# Export screenshots
xcrun xcresulttool export --type file \
  --path TestResults.xcresult \
  --output-path ./Screenshots

# Generate HTML report (using xcparse)
xcparse screenshots TestResults.xcresult ./Screenshots

# Open in Xcode
open TestResults.xcresult
```

## Test Commands Reference

```bash
# Run all UI tests
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:MyAppUITests

# Run specific test class
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:MyAppUITests/LoginUITests

# Run specific test method
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:MyAppUITests/LoginUITests/testLoginSuccess

# Run with test plan
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -testPlan E2ETestPlan

# Run with parallel testing
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -parallel-testing-enabled YES \
  -parallel-testing-worker-count 4

# Generate JUnit report
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  2>&1 | xcpretty -r junit --output test-results.xml

# Run with result bundle
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -resultBundlePath ./TestResults.xcresult

# Run on physical device
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS,id=<DEVICE_UDID>'
```
