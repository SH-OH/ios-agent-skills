# Project Structure & Operations

File organization, naming conventions, modularization, testing, deployment, and planning checklists for iOS projects.

---

## File Structure Template

### Feature-Based Structure (Recommended)

```
ProjectName/
├── App/
│   ├── ProjectNameApp.swift         # App entry point (@main)
│   ├── AppDelegate.swift            # UIKit lifecycle (if needed)
│   └── DependencyContainer.swift    # DI container
│
├── Features/                        # Feature modules
│   ├── Home/
│   │   ├── Views/
│   │   │   ├── HomeView.swift
│   │   │   └── Components/
│   │   │       ├── FeaturedSection.swift
│   │   │       └── QuickActions.swift
│   │   ├── ViewModels/
│   │   │   └── HomeViewModel.swift
│   │   ├── Models/
│   │   │   └── HomeItem.swift
│   │   └── Services/
│   │       └── HomeService.swift
│   │
│   ├── Auth/
│   │   ├── Views/
│   │   │   ├── LoginView.swift
│   │   │   └── SignUpView.swift
│   │   ├── ViewModels/
│   │   │   └── AuthViewModel.swift
│   │   └── Services/
│   │       └── AuthService.swift
│   │
│   └── Settings/
│       ├── Views/
│       └── ViewModels/
│
├── Core/                            # Shared infrastructure
│   ├── Network/
│   │   ├── APIClient.swift
│   │   ├── APIError.swift
│   │   └── Endpoints.swift
│   ├── Storage/
│   │   ├── KeychainManager.swift
│   │   └── UserDefaultsManager.swift
│   └── Extensions/
│       ├── Date+Formatting.swift
│       └── View+Extensions.swift
│
├── UI/                              # Reusable UI components
│   ├── Components/
│   │   ├── LoadingView.swift
│   │   ├── ErrorView.swift
│   │   └── EmptyStateView.swift
│   └── Styles/
│       ├── ButtonStyles.swift
│       └── Colors.swift
│
├── Resources/
│   ├── Assets.xcassets
│   ├── Localizable.strings
│   └── Info.plist
│
└── Tests/
    ├── UnitTests/
    │   ├── Features/
    │   │   ├── Home/
    │   │   │   └── HomeViewModelTests.swift
    │   │   └── Auth/
    │   │       └── AuthViewModelTests.swift
    │   ├── Core/
    │   │   └── Network/
    │   │       └── APIClientTests.swift
    │   └── Mocks/
    │       ├── MockMarketService.swift
    │       └── MockAPIClient.swift
    └── UITests/
        └── Features/
            ├── HomeFlowUITests.swift
            └── AuthFlowUITests.swift
```

---

## File Naming Conventions

| Type | Convention | Example |
|------|-----------|---------|
| SwiftUI View | `{Name}View.swift` | `MarketListView.swift` |
| ViewModel | `{Name}ViewModel.swift` | `MarketListViewModel.swift` |
| Service | `{Name}Service.swift` | `MarketService.swift` |
| Repository | `{Name}Repository.swift` | `ItemRepository.swift` |
| UseCase | `{ActionName}UseCase.swift` | `FetchItemsUseCase.swift` |
| Protocol | `{Name}Protocol.swift` | `MarketServiceProtocol.swift` |
| DTO | `{Name}DTO.swift` | `ItemDTO.swift` |
| Extension | `{Type}+{Category}.swift` | `Date+Formatting.swift` |
| Test | `{Name}Tests.swift` | `MarketListViewModelTests.swift` |
| UI Test | `{Flow}UITests.swift` | `MarketFlowUITests.swift` |
| Mock | `Mock{Name}.swift` | `MockMarketService.swift` |
| TCA Reducer | `{Name}Feature.swift` | `HomeFeature.swift` |
| Style | `{Type}Styles.swift` | `ButtonStyles.swift` |

### Rules

- One primary type per file
- File name matches the primary type name
- Group extensions by the category of functionality they add
- Keep protocol and implementation in separate files when the protocol is shared

---

## SwiftUI vs UIKit Structure

### Pure SwiftUI Project

```
Features/
├── Home/
│   ├── HomeView.swift
│   ├── HomeViewModel.swift
│   └── Components/
```

### Hybrid SwiftUI + UIKit Project

```
Features/
├── Home/
│   ├── Views/
│   │   ├── HomeView.swift              # SwiftUI
│   │   └── LegacyHomeViewController.swift  # UIKit
│   ├── ViewModels/
│   │   └── HomeViewModel.swift
│   └── Representables/
│       └── MapViewRepresentable.swift  # UIViewRepresentable wrapper
```

### When to Use UIKit

- Complex gesture handling not yet supported in SwiftUI
- Camera/media picker customization
- Legacy code migration (wrap with `UIViewControllerRepresentable`)
- Performance-critical views (e.g., high-frequency table updates)

---

## SPM Modularization

For Growth and Enterprise scale apps, use Swift Package Manager to create independent modules.

### Module Structure

```
MyApp/
├── MyApp/                          # Main app target
│   ├── App/
│   └── Resources/
│
├── Packages/
│   ├── CoreKit/                    # Shared utilities
│   │   ├── Package.swift
│   │   └── Sources/
│   │       ├── Networking/
│   │       ├── Storage/
│   │       └── Extensions/
│   │
│   ├── DomainKit/                  # Domain layer
│   │   ├── Package.swift
│   │   └── Sources/
│   │       ├── Entities/
│   │       ├── UseCases/
│   │       └── RepositoryProtocols/
│   │
│   ├── DataKit/                    # Data layer
│   │   ├── Package.swift
│   │   └── Sources/
│   │       ├── Repositories/
│   │       ├── DataSources/
│   │       └── DTOs/
│   │
│   ├── FeatureHome/                # Feature module
│   │   ├── Package.swift
│   │   └── Sources/
│   │       ├── Views/
│   │       └── ViewModels/
│   │
│   └── UIKit/                      # Shared UI components
│       ├── Package.swift
│       └── Sources/
│           ├── Components/
│           └── Styles/
```

### Package.swift Example

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FeatureHome",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "FeatureHome", targets: ["FeatureHome"]),
    ],
    dependencies: [
        .package(path: "../DomainKit"),
        .package(path: "../UIKit"),
    ],
    targets: [
        .target(
            name: "FeatureHome",
            dependencies: ["DomainKit", "UIKit"]
        ),
        .testTarget(
            name: "FeatureHomeTests",
            dependencies: ["FeatureHome"]
        ),
    ]
)
```

### Module Dependency Rules

- Feature modules depend on `DomainKit` and `UIKit`, never on each other
- `DomainKit` has zero external dependencies
- `DataKit` depends only on `DomainKit`
- The main app target assembles all modules

---

## Testing Requirements

### Unit Test Structure

```swift
import XCTest
@testable import ProjectName

final class MarketListViewModelTests: XCTestCase {
    var sut: MarketListViewModel!
    var mockService: MockMarketService!

    override func setUp() {
        super.setUp()
        mockService = MockMarketService()
        sut = MarketListViewModel(marketService: mockService)
    }

    override func tearDown() {
        sut = nil
        mockService = nil
        super.tearDown()
    }

    func test_loadMarkets_success() async {
        // Given
        mockService.marketsToReturn = [.preview]

        // When
        await sut.loadMarkets()

        // Then
        XCTAssertFalse(sut.isLoading)
        XCTAssertNil(sut.error)
        XCTAssertEqual(sut.markets.count, 1)
    }

    func test_loadMarkets_failure() async {
        // Given
        mockService.errorToThrow = APIError.noConnection

        // When
        await sut.loadMarkets()

        // Then
        XCTAssertFalse(sut.isLoading)
        XCTAssertNotNil(sut.error)
        XCTAssertTrue(sut.markets.isEmpty)
    }
}
```

### UI Test Structure

```swift
import XCTest

final class MarketFlowUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launch()
    }

    func test_marketListToDetail() {
        // Navigate to markets
        app.tabBars.buttons["Markets"].tap()

        // Wait for list to load
        let firstMarket = app.cells.firstMatch
        XCTAssertTrue(firstMarket.waitForExistence(timeout: 5))

        // Tap to navigate
        firstMarket.tap()

        // Verify detail view
        XCTAssertTrue(app.navigationBars["Market Details"].exists)
    }
}
```

### Coverage Requirements

| Layer | Minimum Coverage |
|-------|-----------------|
| ViewModels / Reducers | 90%+ |
| Services / UseCases | 85%+ |
| Repositories | 80%+ |
| UI Tests | Critical user flows |
| Overall project | 80%+ line coverage |

### Testing Best Practices

- Use Given/When/Then structure for readability
- One assertion concept per test method
- Mock all external dependencies
- Test both success and failure paths
- Test edge cases: empty data, nil values, cancellation
- Use `@testable import` only in test targets

---

## Deployment Workflow

### Pre-Deployment Checklist

- [ ] All tests passing (`xcodebuild test`)
- [ ] No compiler warnings
- [ ] Version number updated (`CFBundleShortVersionString`)
- [ ] Build number incremented (`CFBundleVersion`)
- [ ] Release notes prepared
- [ ] Screenshots updated (if UI changes)
- [ ] Certificates and provisioning profiles valid
- [ ] Privacy Manifest (`PrivacyInfo.xcprivacy`) up to date
- [ ] Required Reason API usage documented

### Build Commands

```bash
# Clean build
xcodebuild clean -scheme ProjectName

# Build for testing
xcodebuild build-for-testing \
  -scheme ProjectName \
  -destination 'platform=iOS Simulator,name=iPhone 16'

# Run tests
xcodebuild test \
  -scheme ProjectName \
  -destination 'platform=iOS Simulator,name=iPhone 16'

# Archive for distribution
xcodebuild archive \
  -scheme ProjectName \
  -archivePath build/ProjectName.xcarchive \
  -configuration Release
```

### Environment Configuration

```swift
enum AppEnvironment {
    case development
    case staging
    case production

    var baseURL: URL {
        switch self {
        case .development:
            URL(string: "https://dev-api.example.com")!
        case .staging:
            URL(string: "https://staging-api.example.com")!
        case .production:
            URL(string: "https://api.example.com")!
        }
    }

    var logLevel: LogLevel {
        switch self {
        case .development: .debug
        case .staging: .info
        case .production: .error
        }
    }

    static var current: AppEnvironment {
        #if DEBUG
        .development
        #elseif STAGING
        .staging
        #else
        .production
        #endif
    }
}
```

---

## Architecture Decision Records (ADR)

Use ADRs to document significant architectural decisions and their rationale.

### Template

```markdown
# ADR-001: [Decision Title]

## Status
Proposed | Accepted | Deprecated | Superseded by ADR-XXX

## Context
What is the issue or requirement that motivates this decision?
What constraints (team size, timeline, iOS version) affect the choice?

## Decision
What is the architectural change or pattern being adopted?

## Consequences

### Positive
- [Benefit 1]
- [Benefit 2]

### Negative
- [Trade-off 1]
- [Trade-off 2]

## Alternatives Considered
- **[Alternative 1]**: [Why it was rejected]
- **[Alternative 2]**: [Why it was rejected]
```

### Example

```markdown
# ADR-002: Adopt TCA for State Management

## Status
Accepted

## Context
The app has grown to 15+ features with complex state interdependencies.
Multiple developers report difficulty reasoning about state changes in MVVM.
We need exhaustive testability for business-critical flows.

## Decision
Adopt The Composable Architecture (TCA) for all new features.
Existing MVVM features will be migrated gradually during refactoring cycles.

## Consequences

### Positive
- Deterministic, exhaustive testing with TestStore
- Enforced unidirectional data flow across the team
- Clear composition model for feature modules

### Negative
- Steeper learning curve for new team members
- Additional boilerplate compared to plain MVVM
- Lock-in to Point-Free's library release cycle

## Alternatives Considered
- **Keep MVVM**: Rejected due to inconsistent state management across features
- **Redux-like custom solution**: Rejected due to maintenance burden
```

---

## System Design Checklist

### Functional Requirements

- [ ] Core user flows defined and documented
- [ ] Edge cases identified (empty states, errors, offline)
- [ ] Error states handled at each layer
- [ ] Data models and relationships mapped

### Non-Functional Requirements

- [ ] Performance targets set (launch time < 2s, scroll at 60 FPS)
- [ ] Memory budget defined (< 200MB typical usage)
- [ ] Offline support scope determined
- [ ] Accessibility requirements documented (VoiceOver, Dynamic Type)
- [ ] Localization languages identified

### Technical Design

- [ ] Architecture pattern selected (MVVM / TCA / Clean Architecture)
- [ ] Module boundaries defined
- [ ] Data flow documented (state management approach)
- [ ] API contracts agreed with backend team
- [ ] Persistence strategy chosen (SwiftData, Core Data, UserDefaults, Keychain)

### Operations

- [ ] Logging strategy defined (os.Logger, not print)
- [ ] Analytics events documented
- [ ] Crash reporting integrated (Crashlytics, Sentry)
- [ ] App Store deployment pipeline set up
- [ ] CI/CD configured (Xcode Cloud, GitHub Actions, Fastlane)

---

## Planning: App Store Guideline Checks

### High Rejection Rate Items

- [ ] App explorable without login (Guest mode or preview content)
- [ ] Sign in with Apple supported (required if any social login exists)
- [ ] Privacy policy URL valid and accessible
- [ ] No in-app purchase bypass (all digital goods via StoreKit)

### UI/UX Compliance

- [ ] System back gesture works correctly
- [ ] Safe Area respected on all device sizes
- [ ] Dynamic Type supported (Accessibility > Larger Text)
- [ ] Dark Mode supported or gracefully handled

### Technical Compliance

- [ ] Background modes used only when justified
- [ ] Location permission purpose string clearly stated
- [ ] ATT (App Tracking Transparency) implemented before tracking
- [ ] Push notification purpose explained to user before permission prompt

### Accessibility

- [ ] VoiceOver navigable on all screens
- [ ] Dynamic Type scales text appropriately
- [ ] Sufficient color contrast (4.5:1 minimum)
- [ ] Touch targets minimum 44x44pt

### Current Requirements (2024+)

- [ ] EU region: Alternative payment considered (DMA compliance)
- [ ] StoreKit External Purchase Link applied (if applicable)
- [ ] Account deletion option provided in app and on website
- [ ] Privacy Manifest (`PrivacyInfo.xcprivacy`) included
- [ ] Required Reason API usage declared

---

## Red Flags Checklist

### Concurrency

- [ ] No main thread blocking (heavy computation or synchronous I/O)
- [ ] Task cancellation handled in search, pagination, navigation
- [ ] Actor isolation applied to shared mutable state
- [ ] No data race potential (`Sendable` compliance checked)

### Memory

- [ ] No retain cycles (weak/unowned in closures referencing self)
- [ ] NotificationCenter observers removed
- [ ] Timers invalidated on dealloc
- [ ] URLSession tasks cancelled on navigation away

### SwiftUI

- [ ] No business logic inside View body
- [ ] @State not declared in parent when child should own it
- [ ] @Observable used instead of ObservableObject (iOS 17+)
- [ ] View body under 30 lines (extract subviews if larger)

### Security

- [ ] Sensitive data in Keychain, not UserDefaults
- [ ] No hardcoded API keys or secrets
- [ ] Sensitive information not logged
- [ ] Certificate pinning applied for sensitive endpoints (when required)

### Code Quality

- [ ] No force unwrapping (`!`) in production code
- [ ] No `print()` statements in production (use `os.Logger`)
- [ ] All strings localized (no hardcoded user-facing strings)
- [ ] Accessibility identifiers on interactive elements
- [ ] Protocols used for all injectable dependencies
