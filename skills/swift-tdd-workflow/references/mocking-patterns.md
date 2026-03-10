# Mocking Patterns Reference

Strategies for creating test doubles in Swift/iOS projects.

## Protocol-Based Mock

```swift
// 1. Define Protocol
protocol ItemRepositoryProtocol: Sendable {
    func fetchItems() async throws -> [Item]
}

// 2. Create Mock
final class MockItemRepository: ItemRepositoryProtocol, @unchecked Sendable {
    var items: [Item] = []
    var error: Error?
    var fetchItemsCallCount = 0

    func fetchItems() async throws -> [Item] {
        fetchItemsCallCount += 1
        if let error { throw error }
        return items
    }
}

// 3. Use in Test
@Test func fetchItems_updatesItems() async throws {
    let mockRepo = MockItemRepository()
    mockRepo.items = [Item.stub()]
    let sut = HomeViewModel(repository: mockRepo)

    await sut.fetchItems()

    #expect(sut.items.count == 1)
    #expect(mockRepo.fetchItemsCallCount == 1)
}
```

## Actor-Based Mock (Thread-Safe)

No `@unchecked Sendable` needed. Fully safe for concurrent access.

```swift
actor ActorMockItemRepository: ItemRepositoryProtocol {
    var items: [Item] = []
    var error: Error?
    private(set) var fetchItemsCallCount = 0

    func fetchItems() async throws -> [Item] {
        fetchItemsCallCount += 1
        if let error { throw error }
        return items
    }

    func configure(items: [Item]) {
        self.items = items
    }

    func configure(error: Error) {
        self.error = error
    }
}

// Usage
@Test func withActorMock() async throws {
    let mockRepo = ActorMockItemRepository()
    await mockRepo.configure(items: [Item.stub()])

    let sut = HomeViewModel(repository: mockRepo)
    await sut.fetchItems()

    let callCount = await mockRepo.fetchItemsCallCount
    #expect(callCount == 1)
}
```

## Stub Extensions

```swift
extension Item {
    static func stub(
        id: String = "test-id",
        name: String = "Test Item",
        createdAt: Date = .now
    ) -> Item {
        Item(id: id, name: name, createdAt: createdAt)
    }
}

extension [Item] {
    static func stubList(count: Int = 3) -> [Item] {
        (0..<count).map { Item.stub(id: "id-\($0)") }
    }
}
```

## Stub vs Mock vs Fake Comparison

| Type | Purpose | Tracks Calls | Has Logic | Example |
|------|---------|-------------|-----------|---------|
| **Stub** | Returns fixed values | No | No | `StubUserRepository` |
| **Mock** | Verifies interactions | Yes | No | `MockAnalytics` |
| **Fake** | Simplified real impl | No | Yes | `FakeUserRepository` |

### Stub Example

```swift
struct StubUserRepository: UserRepositoryProtocol {
    var result: Result<User, Error> = .success(User(name: "Stub"))

    func fetchUser(id: String) async throws -> User {
        try result.get()
    }
}
```

### Mock Example

```swift
class MockAnalytics: AnalyticsProtocol {
    private(set) var trackedEvents: [String] = []

    func track(event: String) {
        trackedEvents.append(event)
    }
}
```

### Fake Example

```swift
class FakeUserRepository: UserRepositoryProtocol {
    private var storage: [String: User] = [:]

    func save(_ user: User) { storage[user.id] = user }

    func fetchUser(id: String) async throws -> User {
        guard let user = storage[id] else { throw NotFoundError() }
        return user
    }
}
```

## Mock/Stub Strategy with Protocol-Based DI

```swift
// 1. Define Protocol
protocol UserRepositoryProtocol {
    func fetchUser(id: String) async throws -> User
}

// 2. Production Implementation
struct UserRepository: UserRepositoryProtocol {
    private let networkClient: NetworkClient

    func fetchUser(id: String) async throws -> User {
        try await networkClient.request(.user(id: id))
    }
}

// 3. Service with DI
struct UserService {
    private let repository: UserRepositoryProtocol

    init(repository: UserRepositoryProtocol = UserRepository()) {
        self.repository = repository
    }

    func fetchUser(id: String) async throws -> User {
        try await repository.fetchUser(id: id)
    }
}

// 4. Test with Mock
@Test func fetchUser_callsRepository() async throws {
    let mock = MockUserRepository()
    mock.result = .success(User(name: "Test"))
    let sut = UserService(repository: mock)

    let user = try await sut.fetchUser(id: "123")

    #expect(user.name == "Test")
    #expect(mock.fetchCallCount == 1)
}
```

## Test Data Management (Fixtures)

### Enum-Based Fixtures

```swift
enum TestFixtures {
    static let validUser = User(
        id: "test-123",
        name: "Test User",
        email: "test@example.com"
    )

    static func user(
        id: String = "test-123",
        name: String = "Test User"
    ) -> User {
        User(id: id, name: name, email: "\(name.lowercased())@test.com")
    }
}
```

### JSON Fixture Loading

```swift
extension Bundle {
    func loadJSON<T: Decodable>(_ filename: String) throws -> T {
        let url = self.url(forResource: filename, withExtension: "json")!
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// Usage
@Test func decodeUserResponse() throws {
    let response: UserResponse = try Bundle(for: type(of: self))
        .loadJSON("user_response")
    #expect(response.users.count == 3)
}
```

### Factory Pattern for Complex Objects

```swift
struct UserFactory {
    static func make(
        id: String = UUID().uuidString,
        name: String = "Default User",
        role: UserRole = .user,
        isActive: Bool = true,
        createdAt: Date = .now
    ) -> User {
        User(
            id: id,
            name: name,
            role: role,
            isActive: isActive,
            createdAt: createdAt
        )
    }

    static func makeAdmin() -> User {
        make(name: "Admin User", role: .admin)
    }

    static func makeInactive() -> User {
        make(isActive: false)
    }
}
```

## Snapshot Testing

```swift
// Using swift-snapshot-testing library
import SnapshotTesting

final class LoginViewSnapshotTests: XCTestCase {
    func test_loginView_defaultState() {
        let view = LoginView(viewModel: .preview)

        assertSnapshot(
            of: view,
            as: .image(layout: .device(config: .iPhone13Pro))
        )
    }

    func test_loginView_darkMode() {
        let view = LoginView(viewModel: .preview)
            .environment(\.colorScheme, .dark)

        assertSnapshot(
            of: view,
            as: .image(layout: .device(config: .iPhone13Pro))
        )
    }

    func test_loginView_dynamicType() {
        let view = LoginView(viewModel: .preview)
            .environment(\.sizeCategory, .accessibilityExtraExtraLarge)

        assertSnapshot(
            of: view,
            as: .image(layout: .device(config: .iPhone13Pro))
        )
    }

    func test_loginView_errorState() {
        let viewModel = LoginViewModel.preview
        viewModel.errorMessage = "Invalid credentials"

        let view = LoginView(viewModel: viewModel)

        assertSnapshot(
            of: view,
            as: .image(layout: .device(config: .iPhone13Pro))
        )
    }
}
```

## iOS-Specific Edge Cases

### Memory and Lifecycle

```swift
// Test view appears/disappears during async operation
@Test func viewModel_cancelsTask_onDisappear() async {
    let mockRepo = MockItemRepository()
    mockRepo.delay = 5  // Simulate slow network
    let sut = HomeViewModel(repository: mockRepo)

    let task = Task { await sut.fetchItems() }
    task.cancel()

    try? await Task.sleep(for: .milliseconds(100))
    #expect(sut.items.isEmpty)
}

// Test low memory warning
@Test func cache_clearsOnMemoryWarning() {
    let cache = ImageCache()
    cache.store(image: UIImage(), forKey: "test")
    #expect(cache.count == 1)

    NotificationCenter.default.post(
        name: UIApplication.didReceiveMemoryWarningNotification,
        object: nil
    )

    #expect(cache.count == 0)
}
```

### Task Cancellation

```swift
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

### Concurrency

```swift
// Test multiple concurrent requests
@Test func concurrentFetches_doNotCrash() async {
    let mockRepo = MockItemRepository()
    mockRepo.items = [Item.stub()]
    let sut = HomeViewModel(repository: mockRepo)

    await withTaskGroup(of: Void.self) { group in
        for _ in 0..<10 {
            group.addTask { await sut.fetchItems() }
        }
    }

    #expect(!sut.items.isEmpty)
}

// Test Sendable compliance
@Test func mock_isSendable() async {
    let mock = ActorMockItemRepository()
    await mock.configure(items: [Item.stub()])

    // Safe to pass across concurrency boundaries
    let items = try? await mock.fetchItems()
    #expect(items?.count == 1)
}
```

### Device-Specific Considerations

```swift
// Test different configurations
@Test(arguments: [
    ("iPhone SE", CGSize(width: 375, height: 667)),
    ("iPhone 16 Pro Max", CGSize(width: 430, height: 932)),
    ("iPad Pro 13", CGSize(width: 1024, height: 1366))
])
func layout_adaptsToScreenSize(device: String, size: CGSize) {
    let layout = sut.calculateLayout(for: size)
    #expect(layout.columns > 0)
    #expect(layout.itemSize.width <= size.width)
}

// Test dark mode / light mode
@Test(arguments: [ColorScheme.light, ColorScheme.dark])
func theme_appliesCorrectColors(scheme: ColorScheme) {
    let colors = ThemeManager.colors(for: scheme)
    #expect(colors.background != colors.text)
    #expect(colors.primary.opacity > 0)
}

// Test Dynamic Type
@Test(arguments: [
    ContentSizeCategory.extraSmall,
    ContentSizeCategory.large,
    ContentSizeCategory.accessibilityExtraExtraExtraLarge
])
func text_scalesWithDynamicType(size: ContentSizeCategory) {
    let fontSize = sut.scaledFontSize(for: size)
    #expect(fontSize > 0)
}
```

## Network Mock Pattern

```swift
protocol NetworkClientProtocol: Sendable {
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T
}

final class MockNetworkClient: NetworkClientProtocol, @unchecked Sendable {
    var responses: [String: Any] = [:]
    var error: Error?
    var delay: TimeInterval = 0
    private(set) var requestedEndpoints: [Endpoint] = []

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        requestedEndpoints.append(endpoint)

        if delay > 0 {
            try await Task.sleep(for: .seconds(delay))
        }

        if let error { throw error }

        guard let response = responses[endpoint.path] as? T else {
            throw NetworkError.invalidResponse
        }

        return response
    }
}

// Usage
@Test func fetchUser_sendsCorrectEndpoint() async throws {
    let mock = MockNetworkClient()
    mock.responses["/users/123"] = User(name: "Test")
    let sut = UserRepository(network: mock)

    _ = try await sut.fetchUser(id: "123")

    #expect(mock.requestedEndpoints.count == 1)
    #expect(mock.requestedEndpoints[0].path == "/users/123")
}
```
