# Swift Testing Framework Reference

Complete guide to Swift Testing framework (iOS 17+, Xcode 15+).

## @Suite - Test Organization

```swift
import Testing

// Basic suite
@Suite struct UserServiceTests {
    // ...
}

// Named suite with display name
@Suite("User Service Tests")
struct UserServiceTests {
    // ...
}

// Nested suites for grouping
@Suite struct AuthenticationTests {
    @Suite struct LoginTests {
        @Test func validCredentials_returnsUser() { }
        @Test func invalidCredentials_throwsError() { }
    }

    @Suite struct LogoutTests {
        @Test func logout_clearsSession() { }
    }
}
```

### Suite Initialization

```swift
@Suite struct MarketSearchTests {
    let sut: MarketSearchUseCase

    // Called before EACH @Test method (like setUp)
    init() {
        sut = MarketSearchUseCase(repository: MockMarketRepository())
    }

    // Async initialization supported
    init() async throws {
        let config = try await loadTestConfig()
        sut = MarketSearchUseCase(config: config)
    }

    // deinit equivalent to tearDown (struct suites use init only)
}
```

## @Test - Test Declaration

```swift
// Basic test
@Test func fetchUser_returnsValidData() async throws {
    let sut = UserService(repository: MockRepository())
    let user = try await sut.fetchUser(id: "123")
    #expect(user.name == "Test User")
}

// Test with display name
@Test("Fetch user returns valid data")
func fetchUser() async throws {
    // ...
}

// Test with display name and arguments
@Test("Invalid ID throws error", arguments: ["", " ", "invalid"])
func invalidId(id: String) async {
    let sut = UserService(repository: MockRepository())
    await #expect(throws: UserError.invalidId) {
        try await sut.fetchUser(id: id)
    }
}
```

## #expect - Assertions

```swift
// Equality
#expect(result == expected)
#expect(result != unexpected)

// Boolean
#expect(user.isActive)
#expect(!user.isBanned)

// Comparison
#expect(score > 80)
#expect(count <= 100)

// Nil checks
#expect(optionalValue == nil)
#expect(optionalValue != nil)

// String containment
#expect(message.contains("success"))

// Collection checks
#expect(items.isEmpty)
#expect(!items.isEmpty)
#expect(items.count == 5)

// Throwing
#expect(throws: NetworkError.timeout) {
    try await client.fetch(url)
}

// Throwing any error
#expect(throws: (any Error).self) {
    try riskyOperation()
}

// Async throwing
await #expect(throws: CartError.outOfStock) {
    try await sut.execute(item: Item.stub())
}
```

## #require - Unwrapping and Preconditions

```swift
// Unwrap optional (fails test immediately if nil)
@Test func user_hasValidEmail() throws {
    let user = try #require(fetchUser())
    #expect(user.email.contains("@"))
}

// Require condition (fails test immediately if false)
@Test func list_hasItems() throws {
    let items = fetchItems()
    try #require(!items.isEmpty, "Items list must not be empty")
    #expect(items[0].name == "First")
}

// Require with custom message
@Test func config_isValid() throws {
    let config = try #require(loadConfig(), "Config file must exist")
    #expect(config.apiKey.count > 0)
}
```

## Tags for Organization

```swift
// Define tags
extension Tag {
    @Tag static var critical: Self
    @Tag static var network: Self
    @Tag static var slow: Self
    @Tag static var database: Self
    @Tag static var authentication: Self
}

// Apply tags to tests
@Test(.tags(.critical, .network))
func apiCall_succeeds() async throws { }

@Test(.tags(.database))
func saveUser_persistsData() async throws { }

// Apply tags to entire suite
@Suite(.tags(.authentication))
struct LoginTests {
    @Test func validLogin() { }  // Inherits .authentication tag
    @Test(.tags(.critical)) func criticalLogin() { }  // Has both tags
}

// Run specific tags via command line:
// swift test --filter .tags:critical
// swift test --filter .tags:network
```

## Traits for Configuration

### Time Limit

```swift
@Test(.timeLimit(.minutes(1)))
func longRunningOperation_completesInTime() async { }

@Test(.timeLimit(.seconds(30)))
func networkRequest_completesQuickly() async { }
```

### Disabled

```swift
@Test(.disabled("Bug #123 - Fix pending"))
func knownBrokenFeature() { }

@Test(.disabled("Requires hardware not available in CI"))
func hardwareSpecificTest() { }
```

### Serialized Execution

```swift
// Run sequentially, not in parallel
@Test(.serialized)
func databaseOperation() { }

// Serialize an entire suite
@Suite(.serialized)
struct DatabaseTests {
    @Test func write() { }
    @Test func read() { }  // Runs after write
}
```

### Bug Reference

```swift
@Test(.bug("https://github.com/org/repo/issues/42"))
func workaroundForKnownIssue() { }

@Test(.bug(id: 42, "Intermittent failure on CI"))
func flakyOperation() { }
```

### Enabled/Disabled Conditions

```swift
@Test(.enabled(if: ProcessInfo.processInfo.environment["CI"] != nil))
func ciOnlyTest() { }

@Test(.disabled("Not yet implemented"))
func futureFeature() { }
```

## Confirmation (Async Expectations)

Replacement for XCTest's `XCTestExpectation` / `fulfill()` pattern.

### Single Confirmation

```swift
@Test func publisher_emitsValue() async {
    await confirmation("Received value") { confirm in
        let cancellable = viewModel.$items
            .dropFirst()
            .sink { _ in confirm() }

        viewModel.refresh()
    }
}
```

### Multiple Confirmations

```swift
@Test func multipleEvents() async {
    await confirmation("Events received", expectedCount: 3) { confirm in
        eventEmitter.onEvent = { _ in confirm() }
        eventEmitter.emit()
        eventEmitter.emit()
        eventEmitter.emit()
    }
}
```

### Confirmation with Timeout

```swift
@Test(.timeLimit(.seconds(5)))
func asyncCallback_firesWithinTimeout() async {
    await confirmation("Callback fired") { confirm in
        asyncService.onComplete = { confirm() }
        asyncService.start()
    }
}
```

## Parameterized Tests

### Single Argument

```swift
@Test(arguments: ["election", "sports", "crypto"])
func search_returnsResults(query: String) async throws {
    let results = try await sut.search(query: query)
    #expect(!results.isEmpty)
}
```

### Multiple Arguments (Tuple)

```swift
@Test(arguments: [
    ("admin", true),
    ("user", false),
    ("guest", false)
])
func permission_check(role: String, expected: Bool) {
    let result = sut.canDelete(role: role)
    #expect(result == expected)
}
```

### Cartesian Product of Two Collections

```swift
// Tests ALL combinations: 3 x 2 = 6 test cases
@Test(arguments: ["USD", "EUR", "JPY"], [100.0, 0.0])
func convert_handlesAllCurrencies(currency: String, amount: Double) {
    let result = sut.convert(amount: amount, to: currency)
    #expect(result >= 0)
}
```

### Zip Two Collections

```swift
// Tests paired arguments: 3 test cases
@Test(arguments: zip(["admin", "user", "guest"], [true, false, false]))
func permission_check(role: String, expected: Bool) {
    let result = sut.canDelete(role: role)
    #expect(result == expected)
}
```

### Enum-Based Arguments

```swift
enum UserRole: CaseIterable {
    case admin, moderator, user, guest
}

@Test(arguments: UserRole.allCases)
func role_hasCorrectPermissions(role: UserRole) {
    let permissions = sut.permissions(for: role)
    #expect(!permissions.isEmpty)
}
```

## Test Types

### Unit Tests

```swift
@Suite("UserService Tests")
struct UserServiceTests {
    @Test("Fetch user returns valid data")
    func fetchUser() async throws {
        let sut = UserService(repository: MockRepository())
        let user = try await sut.fetchUser(id: "123")
        #expect(user.name == "Test User")
    }

    @Test("Invalid ID throws error", arguments: ["", " ", "invalid"])
    func invalidId(id: String) async {
        let sut = UserService(repository: MockRepository())
        await #expect(throws: UserError.invalidId) {
            try await sut.fetchUser(id: id)
        }
    }
}
```

### Integration Tests

```swift
@Suite("Persistence Integration")
struct PersistenceTests {
    @Test("Save and fetch user")
    func saveAndFetch() async throws {
        let container = try ModelContainer(
            for: User.self,
            configurations: .init(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        let user = User(name: "Test")
        context.insert(user)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<User>())
        #expect(fetched.count == 1)
    }
}
```

## @MainActor Testing

```swift
@Suite("ViewModel Tests")
@MainActor
struct ViewModelTests {
    @Test func loadData_setsLoadingTrue() async {
        let sut = ViewModel()
        Task { await sut.loadData() }
        try? await Task.sleep(for: .milliseconds(10))
        #expect(sut.isLoading == true)
    }
}
```

Apply `@MainActor` to the entire `@Suite` when testing main-actor-isolated types.

### Async Testing Patterns

```swift
// Standard async test
@Test func asyncOperation() async throws {
    let result = try await sut.performAsync()
    #expect(result.isSuccess)
}

// Task cancellation testing
@Test func fetchItems_whenCancelled_stopsGracefully() async {
    let mockRepo = MockItemRepository()
    mockRepo.delay = 5
    let sut = HomeViewModel(repository: mockRepo)

    let task = Task {
        await sut.fetchItems()
    }
    task.cancel()

    try? await Task.sleep(for: .milliseconds(100))
    #expect(sut.items.isEmpty)
}
```

## Coverage Commands

```bash
# Run tests with coverage (Xcode project)
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -enableCodeCoverage YES

# View coverage report as JSON
xcrun xccov view --report --json Build/Logs/Test/*.xcresult

# View coverage report in terminal
xcrun xccov view --report Build/Logs/Test/*.xcresult

# Generate HTML report with xcov
xcov --scheme MyApp --output_directory coverage

# Run specific test suite
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:MyAppTests/LiquidityCalculatorTests

# With result bundle
xcodebuild test \
  -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -enableCodeCoverage YES \
  -resultBundlePath ./TestResults.xcresult

# Swift Package tests
swift test
swift test --filter LiquidityCalculatorTests
swift test --parallel
```

## Issue Recording

```swift
// Record a test issue (does not stop execution)
Issue.record("Something unexpected happened")

// Record with source location
Issue.record("Value was nil", sourceLocation: SourceLocation())

// Conditional issue
if items.count > 1000 {
    Issue.record("Unexpectedly large result set: \(items.count)")
}
```

## Skip Tests

```swift
// Skip unconditionally
@Test(.disabled("Not yet implemented"))
func futureFeature() { }

// Skip conditionally at runtime
@Test func platformSpecific() throws {
    #if !os(iOS)
    throw TestSkipped("iOS only test")
    #endif
    // iOS-specific test code
}
```
