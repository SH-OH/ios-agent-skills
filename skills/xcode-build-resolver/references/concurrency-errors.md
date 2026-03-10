# Concurrency & Modern Swift Error Patterns

Error patterns related to Swift concurrency, newer iOS APIs, macros, and privacy requirements.

## Pattern 8: Swift Concurrency Errors (@MainActor)

**Error:** `Call to main actor-isolated method cannot be made in non-isolated context`

```swift
// ERROR
@MainActor
class ViewModel {
    func updateUI() { /* ... */ }
}

func fetchData() async {
    let vm = ViewModel()
    vm.updateUI() // ERROR: non-isolated context
}

// FIX 1: Use MainActor.run
func fetchData() async {
    let vm = ViewModel()
    await MainActor.run {
        vm.updateUI()
    }
}

// FIX 2: Mark calling function as @MainActor
@MainActor
func fetchData() async {
    let vm = ViewModel()
    vm.updateUI()
}
```

**When to use each fix:**
- `MainActor.run` -- when only part of the function needs main actor isolation
- `@MainActor` on the function -- when the entire function operates on UI state
- `Task { @MainActor in ... }` -- when dispatching from a non-async context

## Pattern 9: Sendable Conformance

**Error:** `Capture of 'self' with non-sendable type 'ViewModel' in '@Sendable' closure`

```swift
// ERROR
class ViewModel {
    var data: [String] = []

    func load() {
        Task {
            await fetchData() // Captures self
        }
    }
}

// FIX 1: Make class Sendable (if thread-safe)
final class ViewModel: Sendable {
    let data: [String] // Must be let for Sendable
}

// FIX 2: Use actor
actor ViewModel {
    var data: [String] = []

    func load() {
        Task {
            await fetchData()
        }
    }
}

// FIX 3: Capture values explicitly
class ViewModel {
    var data: [String] = []

    func load() {
        let currentData = data
        Task { [currentData] in
            // Use currentData instead of self.data
        }
    }
}

// FIX 4: @unchecked Sendable (you guarantee thread safety)
import os

final class ViewModel: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<[String]>(initialState: [])

    var data: [String] {
        get { lock.withLock { $0 } }
        set { lock.withLock { $0 = newValue } }
    }
}

// Alternative with NSLock (targeting iOS < 16)
final class LegacyViewModel: @unchecked Sendable {
    private let lock = NSLock()
    private var _data: [String] = []

    var data: [String] {
        get { lock.withLock { _data } }
        set { lock.withLock { _data = newValue } }
    }
}
```

**Decision guide:**
- Immutable data only -> make `Sendable` with `let` properties
- Mutable state with isolation -> use `actor`
- UI-bound state -> use `@MainActor`
- Legacy code migration -> `@unchecked Sendable` with manual synchronization

## Pattern 10: iOS Version Availability

**Error:** `'NavigationStack' is only available in iOS 16.0 or newer`

```swift
// ERROR
struct ContentView: View {
    var body: some View {
        NavigationStack { // ERROR on iOS 15 target
            Text("Hello")
        }
    }
}

// FIX 1: Add availability check
struct ContentView: View {
    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                Text("Hello")
            }
        } else {
            NavigationView {
                Text("Hello")
            }
        }
    }
}

// FIX 2: Raise deployment target (if acceptable)
// In project settings: iOS Deployment Target = 16.0

// FIX 3: Create wrapper for reuse
struct AdaptiveNavigationStack<Content: View>: View {
    let content: () -> Content

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack(root: content)
        } else {
            NavigationView(content: content)
                .navigationViewStyle(.stack)
        }
    }
}
```

**Common APIs and their minimum iOS versions:**

| API | Minimum iOS |
|-----|-------------|
| `NavigationStack` | iOS 16 |
| `NavigationSplitView` | iOS 16 |
| `.scrollTargetBehavior` | iOS 17 |
| `@Observable` | iOS 17 |
| `SwiftData` | iOS 17 |
| `TipKit` | iOS 17 |
| `MeshGradient` | iOS 18 |

## Pattern 11: Swift 6 Strict Concurrency (iOS 18+ / Xcode 16+)

**Error:** `Passing closure as a 'sending' parameter risks causing data races`

```swift
// ERROR
class DataManager {
    var items: [String] = []

    func process() {
        Task {
            items.append("new") // ERROR in Swift 6 strict mode
        }
    }
}

// FIX 1: Use actor
actor DataManager {
    var items: [String] = []

    func process() {
        Task {
            await self.items.append("new")
        }
    }
}

// FIX 2: MainActor isolation for UI-bound classes
@MainActor
class DataManager {
    var items: [String] = []

    func process() {
        Task { @MainActor in
            items.append("new")
        }
    }
}

// FIX 3: nonisolated(unsafe) for legacy code migration
class LegacyManager {
    nonisolated(unsafe) static var shared = LegacyManager()
    nonisolated(unsafe) var cache: [String: Any] = [:]
}

// FIX 4: @preconcurrency import for third-party libraries not yet updated
@preconcurrency import SomeOldLibrary

// FIX 5: Temporary -- suppress warning (not recommended for production)
// Build Settings > Swift Compiler - Upcoming Features
// SWIFT_UPCOMING_FEATURE_STRICT_CONCURRENCY = minimal
```

**Migration strategy for Swift 6:**
1. Start with `SWIFT_STRICT_CONCURRENCY = targeted` to see warnings
2. Fix `Sendable` conformance issues first
3. Add `@MainActor` to UI-bound types
4. Convert shared mutable state to `actor` types
5. Use `@preconcurrency import` for third-party libraries as a temporary measure
6. Escalate to `SWIFT_STRICT_CONCURRENCY = complete` when ready

## Pattern 12: SwiftData Errors (iOS 17+)

**Error:** `Type 'User' does not conform to protocol 'PersistentModel'`

```swift
// ERROR
class User {
    var name: String
    init(name: String) { self.name = name }
}

// FIX: Add @Model macro
import SwiftData

@Model
class User {
    var name: String
    init(name: String) { self.name = name }
}
```

**Error:** `@Query` not working -- no results returned

```swift
// ERROR: modelContainer not set in the view hierarchy
struct ContentView: View {
    @Query var users: [User]

    var body: some View {
        List(users) { user in
            Text(user.name)
        }
    }
}

// FIX: Ensure modelContainer is set in App
@main
struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: User.self)
    }
}
```

**SwiftData requirements:**
- Classes only (not structs)
- All stored properties must use `var` (not `let`)
- Properties must have default values or be set in `init`
- `@Model` macro generates `PersistentModel` conformance
- `.modelContainer` must be attached to the scene or a parent view

## Pattern 13: Observable Macro Errors (iOS 17+)

**Error:** `@Observable requires iOS 17.0 or newer`

```swift
// FIX 1: For iOS 17+ projects -- use @Observable directly
@Observable
class ViewModel {
    var count = 0
}

// FIX 2: For iOS 16 and below -- use ObservableObject
class ViewModel: ObservableObject {
    @Published var count = 0
}

// FIX 3: Protocol-based abstraction for backward compatibility
protocol ViewModelProtocol: AnyObject {
    var count: Int { get set }
}

@available(iOS 17.0, *)
@Observable
final class ModernViewModel: ViewModelProtocol {
    var count = 0
}

final class LegacyViewModel: ObservableObject, ViewModelProtocol {
    @Published var count = 0
}

// Factory
enum ViewModelFactory {
    static func create() -> any ViewModelProtocol {
        if #available(iOS 17.0, *) {
            return ModernViewModel()
        } else {
            return LegacyViewModel()
        }
    }
}

// Better: Generic factory (avoids existential overhead)
enum ViewModelBuilder {
    @ViewBuilder
    static func makeView<Content: View>(
        @ViewBuilder content: @escaping (any ViewModelProtocol) -> Content
    ) -> some View {
        if #available(iOS 17.0, *) {
            content(ModernViewModel())
        } else {
            content(LegacyViewModel())
        }
    }
}
```

## Pattern 14: Privacy Manifest Errors (iOS 17+)

**Error:** `ITMS-91053: Missing API declaration`

App uses a required-reason API but `PrivacyInfo.xcprivacy` is missing.

```swift
// FIX: Create PrivacyInfo.xcprivacy in your target
// File > New > File > App Privacy (iOS)
```

**Example PrivacyInfo.xcprivacy content:**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>NSPrivacyAccessedAPITypes</key>
    <array>
        <dict>
            <key>NSPrivacyAccessedAPIType</key>
            <string>NSPrivacyAccessedAPICategoryUserDefaults</string>
            <key>NSPrivacyAccessedAPITypeReasons</key>
            <array>
                <string>CA92.1</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
```

**Common API categories and reasons:**

| Category | Reason Code | Description |
|----------|-------------|-------------|
| `UserDefaults` | `CA92.1` | App-specific data |
| `FileTimestamp` | `C617.1` | App's container |
| `DiskSpace` | `E174.1` | Write/delete operations |
| `SystemBootTime` | `35F9.1` | Calculate elapsed time |

**Error:** `ITMS-91061: Missing NSPrivacyTracking or NSPrivacyTrackingDomains`

```xml
<!-- Add tracking declaration to PrivacyInfo.xcprivacy -->
<key>NSPrivacyTracking</key>
<false/>

<key>NSPrivacyTrackingDomains</key>
<array>
    <!-- List domains if tracking is true -->
</array>

<key>NSPrivacyCollectedDataTypes</key>
<array>
    <!-- Required if you collect any user data -->
</array>
```

**Tip:** Use Apple's Privacy Report to identify which APIs need declarations:
Product > Build for > Testing > Generate Privacy Report

## Pattern 15: Macro Expansion Errors (Swift 5.9+ / Xcode 15+)

**Error:** `External macro implementation type 'SomeMacro' could not be found`

Macro plugin not built or not found.

```swift
// FIX 1: Clean and rebuild
// Product > Clean Build Folder (Cmd+Shift+K), then rebuild

// FIX 2: Check macro target is included in scheme
// Edit Scheme > Build > Add macro target if missing
```

**Error:** `Macro expansion produces invalid Swift code`

```swift
// ERROR: @Model requires var, not let
@Model
class User {
    var name: String = ""
    let id: UUID  // ERROR
}

// FIX: Follow macro requirements
@Model
class User {
    var name: String = ""
    var id: UUID = UUID()  // Must be var with default value
}
```

**Error:** `Type 'X' does not conform to protocol 'Y'` (after macro expansion)

```swift
// FIX: Check macro documentation for required property types
// For @Observable: ensure properties are not lazy or computed-only
// For @Model: ensure all properties are persistable types
```

**Debugging macros:**
- Right-click on macro > Expand Macro
- Or: Editor > Expand All Macros
- Review the expanded code to understand what the macro generates
