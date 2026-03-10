# Concurrency & Performance Checks

Complete checklist for Swift concurrency safety, Combine memory management, and iOS performance review.

## Swift 6 Concurrency Checks

### @MainActor Verification

Ensure all UI-related code runs on the main actor.

- [ ] **ViewModels updating `@Published` properties are `@MainActor`** -- SwiftUI views observe published properties on the main thread. The ViewModel must guarantee main-actor isolation.
- [ ] **UI updates in callbacks use `@MainActor`** -- Completion handlers and delegate callbacks that update UI state must dispatch to the main actor.
- [ ] **`@MainActor` applied at class level, not per-method** -- Applying `@MainActor` to the entire class is preferred over annotating individual methods, which risks missing a method.
- [ ] **`MainActor.run` used sparingly** -- Prefer `@MainActor` annotation over explicit `MainActor.run {}` blocks. Use `MainActor.run` only for brief, isolated main-actor work inside non-isolated contexts.

```swift
// BAD: Missing @MainActor on ViewModel
final class HomeViewModel: ObservableObject {
    @Published var items: [Item] = []
    func load() {
        Task {
            items = await fetchItems() // May update off main actor
        }
    }
}

// GOOD: @MainActor at class level
@MainActor
final class HomeViewModel: ObservableObject {
    @Published var items: [Item] = []
    func load() {
        Task {
            items = await fetchItems() // Inherits MainActor isolation
        }
    }
}
```

### Sendable Compliance

Verify types crossing actor boundaries conform to `Sendable`.

- [ ] **Value types (structs, enums) with only Sendable stored properties conform to `Sendable`** -- Add explicit conformance or verify automatic conformance.
- [ ] **Reference types (classes) crossing actor boundaries are `Sendable`** -- Classes must be `final` with immutable stored properties, or use `@unchecked Sendable` with internal synchronization.
- [ ] **Closures passed across actor boundaries are `@Sendable`** -- Ensure captured values are Sendable. Watch for implicit captures of non-Sendable types.
- [ ] **`@unchecked Sendable` justified and documented** -- Every use of `@unchecked Sendable` must have a comment explaining the thread-safety mechanism (lock, queue, atomic).
- [ ] **Global/static mutable state is actor-isolated or Sendable** -- Mutable global variables and static properties must be protected.

```swift
// BAD: Non-Sendable class crossing actor boundary
class UserSession {
    var token: String = ""
}

// GOOD: Sendable with internal synchronization
final class UserSession: @unchecked Sendable {
    private let lock = NSLock()
    private var _token: String = ""
    var token: String {
        get { lock.withLock { _token } }
        set { lock.withLock { _token = newValue } }
    }
}

// BETTER: Actor-based isolation
actor UserSession {
    var token: String = ""
}
```

### Task Cancellation

Verify that Tasks are cancelled when their owning scope ends.

- [ ] **Long-running Tasks stored and cancelled on deinit** -- Tasks that outlive a screen or ViewModel must be explicitly cancelled.
- [ ] **`Task.isCancelled` or `Task.checkCancellation()` checked in loops** -- Long-running work inside Tasks must periodically check for cancellation.
- [ ] **`withTaskCancellationHandler` used for bridging cancellation** -- When wrapping callback-based APIs in async/await, propagate cancellation to the underlying operation.
- [ ] **`.task` modifier preferred in SwiftUI** -- SwiftUI's `.task` modifier automatically cancels the Task when the view disappears.

```swift
// BAD: Task never cancelled
final class SearchViewModel {
    func search(_ query: String) {
        Task { // Leaked if ViewModel deallocates
            let results = await api.search(query)
            self.results = results
        }
    }
}

// GOOD: Task cancelled on new search or deinit
@MainActor
final class SearchViewModel: ObservableObject {
    private var searchTask: Task<Void, Never>?

    func search(_ query: String) {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300)) // Debounce
            guard !Task.isCancelled else { return }
            results = await api.search(query)
        }
    }

    deinit { searchTask?.cancel() }
}
```

### Actor Isolation

Verify that actor isolation boundaries are correctly maintained.

- [ ] **No `nonisolated` overuse** -- `nonisolated` should be used intentionally for computed properties or methods that truly do not access actor state. Overuse defeats the purpose of actor isolation.
- [ ] **Cross-actor calls are `await`ed** -- Calling a method on a different actor without `await` is a compile error in Swift 6. Verify all call sites.
- [ ] **Actor reentrancy considered** -- Actor methods can be interleaved at suspension points. Verify that state assumptions hold across `await` calls within actor methods.
- [ ] **`isolated` parameter used correctly** -- When passing actor-isolated values to functions, use the `isolated` keyword to maintain isolation without requiring `await`.

```swift
// BAD: State assumption broken by reentrancy
actor Counter {
    var count = 0
    func incrementTwice() async {
        count += 1
        await someAsyncWork() // Another call could modify count here
        count += 1 // May not result in original + 2
    }
}

// GOOD: Capture state before suspension
actor Counter {
    var count = 0
    func incrementTwice() async {
        count += 1
        let snapshot = count
        await someAsyncWork()
        count = snapshot + 1
    }
}
```

## Combine Memory Management

If the project uses Combine, verify these memory management patterns.

- [ ] **`AnyCancellable` stored in `Set<AnyCancellable>`** -- Cancellables that are not stored are immediately deallocated, causing the subscription to end.
- [ ] **`sink` stores its cancellable** -- Every `sink` call returns an `AnyCancellable` that must be retained for the subscription to remain active.
- [ ] **`assign(to:on:)` avoided for `@Published`** -- `assign(to:on:)` retains the target object strongly, creating a retain cycle. Use `assign(to: &$property)` for `@Published` properties.
- [ ] **`.receive(on: DispatchQueue.main)` used for UI updates** -- Unless the sink closure is `@MainActor`, Combine pipelines delivering to UI must switch to the main queue.
- [ ] **No unbounded `buffer` causing memory growth** -- If using `buffer(size:prefetch:whenFull:)`, verify the size is bounded and the `whenFull` strategy is appropriate.

```swift
// BAD: Retain cycle with assign(to:on:)
class ViewModel: ObservableObject {
    @Published var value = ""
    init() {
        publisher
            .assign(to: \.value, on: self) // Strong reference to self
            .store(in: &cancellables)
    }
}

// GOOD: Use assign(to:) for @Published
class ViewModel: ObservableObject {
    @Published var value = ""
    init() {
        publisher
            .assign(to: &$value) // No retain cycle
    }
}
```

## Performance Checks

### SwiftUI Performance

- [ ] **View body under 30 lines** -- Large body properties are hard to diff and often trigger unnecessary recomputations. Extract subviews.
- [ ] **No business logic in View body** -- The body property should only describe UI. Move logic to ViewModel or helper methods.
- [ ] **No unnecessary `@State` recreations** -- `@State` initial values are set once. Verify that `@State` is not being reset unintentionally in parent view updates.
- [ ] **`@Observable` used instead of `ObservableObject` (iOS 17+)** -- `@Observable` provides finer-grained observation, reducing unnecessary view updates. Use `@Bindable` instead of `@ObservedObject`.
- [ ] **`Equatable` conformance on input data** -- Types used as view inputs should conform to `Equatable` to help SwiftUI's diffing engine skip unnecessary updates.
- [ ] **Animation uses explicit value binding** -- `.animation(.default)` (deprecated) applies to all changes. Use `.animation(.default, value: someValue)` or `withAnimation { }`.
- [ ] **Heavy computation deferred with `.task` or `onAppear`** -- Expensive work must not run synchronously in `body` or `init`.

### Memory Performance

- [ ] **Large images downsampled** -- Full-resolution images should be downsampled to the display size using `ImageIO` or similar techniques.
- [ ] **Image caching implemented** -- Repeated network image loads should use `NSCache` or a library like Kingfisher/Nuke.
- [ ] **Memory warnings handled** -- Implement `didReceiveMemoryWarning` or observe `UIApplication.didReceiveMemoryWarningNotification` to release caches.
- [ ] **No unbounded collection growth** -- Arrays, dictionaries, and caches must have size limits or eviction policies.
- [ ] **Large data not held in memory unnecessarily** -- Stream large files instead of loading entirely into memory. Use `Data(contentsOf:options: .mappedIfSafe)` for read-only access.

### CPU / Battery Performance

- [ ] **No short-interval Timers running unnecessarily** -- Timers with intervals under 1 second drain battery. Invalidate when not visible.
- [ ] **No continuous location updates when not needed** -- Use `requestLocation()` for one-time location or `allowsBackgroundLocationUpdates` only when actively navigating.
- [ ] **Background tasks respect time limits** -- `BGTaskScheduler` tasks must complete within the allotted time or call `setTaskCompleted`.
- [ ] **Efficient algorithms used** -- Flag O(n^2) operations on collections that could grow large. Prefer O(n log n) or O(n) alternatives.
- [ ] **Push notifications preferred over polling** -- Periodic polling wastes battery and network. Use APNs or WebSocket for real-time updates.

### Network Performance

- [ ] **Request caching configured** -- Use `URLCache` or HTTP caching headers to avoid redundant network calls.
- [ ] **Pagination implemented for large lists** -- Endpoints returning unbounded lists must use cursor-based or offset pagination.
- [ ] **No redundant API calls** -- Verify that the same endpoint is not called multiple times for the same data within a short window.
- [ ] **Images lazy loaded** -- Images in lists/grids should load on demand, not all at once. Use `AsyncImage` or a lazy loading library.
- [ ] **Offline support for critical features** -- Core functionality should work offline using cached data with appropriate staleness indicators.
