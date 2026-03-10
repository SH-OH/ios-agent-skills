# Concurrency Patterns

Comprehensive concurrency patterns for Swift, covering async/await, actors, Sendable, Swift 6.2 features, Observation, and logging.

## async/await Best Practices

### Prefer async/await Over Legacy Patterns

```swift
// PREFERRED: Swift Concurrency (async/await, actors)
func fetchUser() async throws -> User {
    let (data, _) = try await URLSession.shared.data(from: url)
    return try JSONDecoder().decode(User.self, from: data)
}

// AVOID: Dispatch (only for maintaining legacy code)
DispatchQueue.global().async { ... }

// AVOID: Combine (unless the user explicitly prefers it)
URLSession.shared.dataTaskPublisher(for: url)
    .map(\.data)
    .decode(type: User.self, decoder: JSONDecoder())
    .sink { ... }
```

## Parallel Execution with TaskGroup

Use `async let` for a known number of concurrent operations. Use `TaskGroup` when the number of tasks is dynamic.

### async let (Fixed Number of Tasks)

```swift
func loadDashboard() async throws -> Dashboard {
    async let users = fetchUsers()
    async let markets = fetchMarkets()
    async let stats = fetchStats()

    return try await Dashboard(
        users: users,
        markets: markets,
        stats: stats
    )
}

// BAD: Sequential when parallel is possible
func loadDashboard() async throws -> Dashboard {
    let users = try await fetchUsers()     // Blocks
    let markets = try await fetchMarkets() // Waits for users
    let stats = try await fetchStats()     // Waits for markets

    return Dashboard(users: users, markets: markets, stats: stats)
}
```

### TaskGroup (Dynamic Number of Tasks)

```swift
func processItems(_ items: [Item]) async throws -> [ProcessedItem] {
    try await withThrowingTaskGroup(of: ProcessedItem.self) { group in
        for item in items {
            group.addTask {
                try await process(item)
            }
        }

        var results: [ProcessedItem] = []
        for try await result in group {
            results.append(result)
        }
        return results
    }
}
```

## @MainActor Explicit Declaration

Always use explicit `@MainActor` annotation for types that update UI.

```swift
// CORRECT: Explicit @MainActor
@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: Profile?

    func loadProfile() async {
        profile = await profileService.fetch()
    }
}

// WRONG: Implicit, unclear thread safety
class ProfileViewModel: ObservableObject {
    var profile: Profile?

    func loadProfile() {
        Task {
            profile = await profileService.fetch()  // Swift 6 error
        }
    }
}
```

## Sendable Compliance

All types crossing concurrency boundaries must conform to `Sendable`.

```swift
// CORRECT: Sendable-safe types
struct UserData: Sendable {
    let id: UUID
    let name: String
}

// CORRECT: @Sendable closure
Task { @Sendable in
    await performWork()
}

// WRONG: Non-Sendable type captured across isolation boundary
let viewModel = ViewModel()  // Non-Sendable class
Task {
    await viewModel.load()  // Capture warning in Swift 6
}
```

## Task Cancellation

Always check for cancellation after async work and clean up resources appropriately.

```swift
@MainActor
final class SearchViewModel: ObservableObject {
    private var searchTask: Task<Void, Never>?

    func search(query: String) {
        // Cancel previous search
        searchTask?.cancel()

        searchTask = Task {
            // Check cancellation before starting
            guard !Task.isCancelled else { return }

            let results = try? await searchService.search(query)

            // Check again after async work
            guard !Task.isCancelled else { return }

            self.results = results ?? []
        }
    }

    deinit {
        searchTask?.cancel()
    }
}
```

## Swift 6.2 Concurrency Features (iOS 26+ / Xcode 26+)

### MainActor Default Inference

In Swift 6.2, apps, scripts, and executable targets automatically infer MainActor. This provides UI safety without explicit `@MainActor` declarations on every type.

### @concurrent: Background Offloading

Use `@concurrent` to explicitly opt functions out of the default MainActor isolation for background work.

```swift
nonisolated struct PhotoProcessor {
    @concurrent
    func process(data: Data) async -> ProcessedPhoto? {
        // Runs on a background thread
        // Perform heavy computation here
    }
}
```

### Isolated Conformances

Conformances can be restricted to a specific actor's isolation domain.

```swift
extension StickerModel: @MainActor Exportable {
    func export() {
        photoProcessor.exportAsPNG()
    }
}
```

### Data-Race Safety Improvements

Swift 6.2 maintains single-threaded defaults, reducing false-positive data race errors.

```swift
class ImageEditor {
    func extractSticker(data: Data, with id: String?) async -> Sticker? {
        // No data race errors in Swift 6.2 with default isolation
    }
}
```

## Actor Pattern

Use actors to protect mutable state from data races.

```swift
actor CacheManager {
    private var cache: [String: Data] = [:]

    func get(_ key: String) -> Data? {
        cache[key]
    }

    func set(_ key: String, data: Data) {
        cache[key] = data
    }

    func clear() {
        cache.removeAll()
    }
}

// Usage
let cache = CacheManager()
await cache.set("user", data: userData)
if let cached = await cache.get("user") {
    // Use cached data
}
```

## Observation (iOS 17+)

The modern approach using the `@Observable` macro replaces `ObservableObject` and `@Published`.

```swift
// Modern approach (iOS 17+)
@Observable
@MainActor
final class ProfileViewModel {
    private(set) var profile: Profile?
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()

    func loadProfile() async {
        profile = await profileService.fetch()
    }
}

// In SwiftUI View
struct ProfileView: View {
    @Bindable var viewModel: ProfileViewModel

    var body: some View {
        // Automatically tracks changes
        Text(viewModel.profile?.name ?? "Loading...")
    }
}
```

### Pre-iOS 17 (ObservableObject)

```swift
@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: Profile?

    func loadProfile() async {
        profile = await profileService.fetch()
    }
}

struct ProfileView: View {
    @StateObject private var viewModel = ProfileViewModel()

    var body: some View {
        Text(viewModel.profile?.name ?? "Loading...")
    }
}
```

## Logging (os_log / Logger)

### Logger (iOS 14+)

Use structured logging with `os.Logger` instead of `print()`.

```swift
import os

private let logger = Logger(subsystem: "com.company.app", category: "Network")

// Log levels
logger.debug("Request started")           // Development only
logger.info("User logged in")             // General information
logger.notice("Cache cleared")            // Notable events
logger.warning("Rate limit approaching")  // Potential issues
logger.error("Request failed: \(error.localizedDescription, privacy: .public)")
logger.fault("Critical system error")     // Severe errors

// Privacy: Mask sensitive data in release builds
logger.info("User: \(user.email, privacy: .private)")  // Shows <private> in release
logger.info("ID: \(user.id, privacy: .public)")        // Always visible
```

### print() is Forbidden in Production

```swift
// NEVER in production code
print("Debug: \(value)")
debugPrint(object)

// Use Logger instead
logger.debug("Debug: \(value)")

// Or use preprocessor for development-only output
#if DEBUG
print("Development only message")
#endif
```

## Concurrency Checklist

- [ ] Explicit `@MainActor` declaration on UI-updating types
- [ ] Verify `Sendable` conformance for types crossing isolation boundaries
- [ ] Handle `Task` cancellation (check `Task.isCancelled` after async work)
- [ ] Use `nonisolated` explicitly when needed
- [ ] Use `async let` or `TaskGroup` for parallel work instead of sequential awaits
- [ ] Cancel tasks in `deinit` or when they become irrelevant
- [ ] Use `[weak self]` in `Task` closures for class-based types
- [ ] No `print()` in production -- use `os_log`/`Logger`
- [ ] No hardcoded values -- use constants or configuration
