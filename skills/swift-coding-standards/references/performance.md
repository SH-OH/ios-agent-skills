# Performance

Performance patterns, value types, file organization, protocol-oriented design, type safety, and code smell detection for Swift and iOS development.

## Lazy Properties

Use lazy initialization for expensive objects that may not always be needed.

```swift
class ViewModel {
    lazy var dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    lazy var expensiveModel: MLModel = {
        try! MLModel(contentsOf: modelURL)
    }()
}
```

Use `lazy` for computed properties that are expensive. Avoid `lazy` when the property is always accessed immediately.

## Collection Operations

### Lazy Evaluation for Large Collections

```swift
// GOOD: Lazy evaluation -- processes only what is needed
let processedItems = items.lazy
    .filter { $0.isActive }
    .map { $0.transformed }
    .prefix(10)

// BAD: Eagerly processes the entire array
let processedItems = items
    .filter { $0.isActive }  // Processes ALL items
    .map { $0.transformed }  // Transforms ALL filtered items
    .prefix(10)              // Only uses first 10
```

### Use Appropriate Collection Types

```swift
// O(1) lookup with Set
let uniqueIds = Set(items.map(\.id))

// O(1) lookup with Dictionary
let idToItem = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })

// Avoid linear search through arrays for lookups
// BAD: O(n) for each lookup
let found = items.first { $0.id == targetId }
```

## Avoid Retain Cycles

### Weak Self in Closures

```swift
// GOOD: Weak self prevents retain cycle
class ViewModel: ObservableObject {
    func loadData() {
        Task { [weak self] in
            guard let self else { return }
            let data = try await fetchData()
            await MainActor.run {
                self.items = data
            }
        }
    }
}

// BAD: Strong reference cycle
class ViewModel: ObservableObject {
    func loadData() {
        Task {
            let data = try await fetchData()
            self.items = data  // Captures self strongly
        }
    }
}
```

### Memory Management Checklist

- [ ] `[weak self]` in escaping closures and `Task` blocks for class types
- [ ] `[unowned self]` only when the lifetime is guaranteed (rare)
- [ ] No strong reference cycles between delegates and owners
- [ ] Cancel tasks and subscriptions in `deinit`

## Value Types & Immutability

### Prefer struct Over class

Structs provide value semantics with copy-on-write, eliminating many categories of bugs related to shared mutable state.

```swift
// CORRECT: Value type (Copy-on-Write)
struct User {
    let id: UUID
    let name: String
    let email: String
}

// AVOID: Reference type (side effects possible)
class MutableUser {
    var name: String  // Can be modified externally
}
```

### Prefer let Over var

```swift
// CORRECT: Immutable by default
let user = User(id: UUID(), name: "John", email: "john@example.com")

// WRONG: Unnecessary mutability
var user = User(...)  // Use let if not mutating
```

### Copy Instead of Mutate Pattern

Create functional update methods instead of mutating properties directly.

```swift
// CORRECT: Functional update
extension User {
    func withName(_ name: String) -> User {
        User(id: id, name: name, email: email)
    }

    func withEmail(_ email: String) -> User {
        User(id: id, name: name, email: email)
    }
}

let updatedUser = user.withName("Jane")

// WRONG: Direct mutation
user.name = "Jane"  // Compile error if struct is let
```

## File Organization Guidelines

### Size Limits

| File Type | Preferred | Maximum | Action if Exceeded |
|-----------|-----------|---------|-------------------|
| SwiftUI View | 100-200 lines | 300 | Extract to subviews |
| ViewModel | 200-300 lines | 500 | Extract to use cases |
| ViewController | 200-400 lines | 600 | Extract to child VCs |
| Model | 50-100 lines | 200 | Split into components |
| Extension | 50-100 lines | 150 | Split by functionality |
| Function | Under 40 lines | 80 | Extract helper functions |

### General Rules

- 1 major type per file
- Nesting under 3 levels
- Total file under 500 lines (max 800)
- No unused imports or dead code
- No TODO/FIXME without a tracking issue
- No commented-out code

### Feature-Based Structure

```
Features/
├── Login/
│   ├── LoginView.swift           # Main view
│   ├── LoginViewModel.swift      # State management
│   ├── LoginUseCase.swift        # Business logic
│   ├── LoginModel.swift          # Data models
│   └── Components/               # Reusable subviews
│       ├── LoginHeader.swift
│       └── LoginForm.swift
Core/
├── Network/
│   ├── APIClient.swift
│   └── Endpoints.swift
├── Storage/
│   ├── KeychainManager.swift
│   └── UserDefaultsManager.swift
└── Extensions/
    ├── String+Extensions.swift
    └── Date+Extensions.swift
```

### SwiftUI vs UIKit Structure

**SwiftUI (Composition-focused):**
```
Features/Profile/
├── ProfileView.swift           # 100-200 lines
├── ProfileViewModel.swift
├── Components/                 # Reusable subviews
│   ├── ProfileHeader.swift     # 50-100 lines each
│   ├── ProfileStats.swift
│   └── ProfileActions.swift
└── ProfileModel.swift
```

**UIKit (Inheritance + Delegate-focused):**
```
Features/Profile/
├── ProfileViewController.swift # 200-400 lines
├── ProfileView.swift           # Custom UIView
├── ProfileViewModel.swift
├── Cells/                      # Table/Collection cells
│   └── ProfileCell.swift
└── ProfileModel.swift
```

### SPM Modularization

```
MyApp/
├── App/                        # Main target
│   └── MyApp.swift
├── Packages/
│   ├── Core/                   # Shared utilities
│   ├── Domain/                 # Business logic
│   ├── Data/                   # Repository, API
│   └── Feature-Login/          # Feature module
│       └── Sources/FeatureLogin/
│           ├── Public/         # External interface
│           └── Internal/       # Implementation
└── Package.swift
```

## Protocol-Oriented Design

### Protocol with Default Implementation

```swift
protocol Loadable {
    associatedtype Output
    var isLoading: Bool { get }
    var error: Error? { get }
    func load() async throws -> Output
}

extension Loadable {
    var hasError: Bool { error != nil }
}
```

### Protocol Composition

```swift
typealias DataSource = Loadable & Identifiable & Hashable
```

### Protocol over Inheritance

Prefer protocol conformance and composition over class inheritance hierarchies. Protocols enable horizontal code reuse without the rigidity of vertical inheritance.

## Type Safety Patterns

### Strong Typing with Custom Types

```swift
// GOOD: Type-safe identifiers prevent mixing IDs
struct MarketID: Hashable {
    let rawValue: String
}

struct Market {
    let id: MarketID
    let name: String
    let status: MarketStatus
    let createdAt: Date
}

func getMarket(id: MarketID) async throws -> Market { }

// BAD: Raw types lose type safety
func getMarket(id: String) async throws -> [String: Any] { }
```

### Validated Types

```swift
struct Email: RawRepresentable, Codable, Sendable {
    let rawValue: String

    init?(rawValue: String) {
        guard rawValue.contains("@"),
              rawValue.contains("."),
              rawValue.count >= 5 else {
            return nil
        }
        self.rawValue = rawValue
    }
}

// Type system prevents invalid emails
func sendEmail(to email: Email) { }
```

### Enums for Fixed States

```swift
enum MarketStatus: String, Codable {
    case active
    case resolved
    case closed
}
```

## Code Smell Detection

Watch for these anti-patterns and address them proactively.

### 1. Massive View Controllers / ViewModels

```swift
// BAD: 500+ lines, too much responsibility
class ViewController: UIViewController {
    // Networking, UI setup, data processing all in one place
}

// GOOD: Split into focused components
class MarketListViewController: UIViewController { }
class MarketListViewModel { }
class MarketService { }
```

**Fix:** Extract business logic into use cases, networking into services, and UI into subviews or child view controllers.

### 2. Force Unwrapping

```swift
// BAD: Crashes on nil
let url = URL(string: urlString)!
let value = dictionary["key"]!

// GOOD: Safe unwrapping with meaningful error handling
guard let url = URL(string: urlString) else {
    throw ValidationError.invalidURL
}

if let value = dictionary["key"] {
    // Use value
}
```

**Exception:** `@IBOutlet` properties and cases where `nil` truly indicates a programmer error (use `preconditionFailure` with a message).

### 3. Magic Numbers

```swift
// BAD: Unexplained numbers
if retryCount > 3 { }
DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { }

// GOOD: Named constants
private enum Constants {
    static let maxRetries = 3
    static let debounceDelay: TimeInterval = 0.5
}

if retryCount > Constants.maxRetries { }
```

### 4. Deep Nesting

```swift
// BAD: Hard to follow
func process() {
    if condition1 {
        if condition2 {
            if condition3 {
                // Deeply nested logic
            }
        }
    }
}

// GOOD: Guard early return
func process() {
    guard condition1 else { return }
    guard condition2 else { return }
    guard condition3 else { return }
    // Flat logic
}
```

### 5. God Objects

A single class or struct that knows about everything and does everything. Split responsibilities following the Single Responsibility Principle.

### 6. Stringly-Typed Code

```swift
// BAD: Using strings for type-safe concepts
func handleAction(_ action: String) {
    if action == "delete" { }
    else if action == "edit" { }
}

// GOOD: Use enums
enum Action {
    case delete
    case edit
}

func handleAction(_ action: Action) {
    switch action {
    case .delete: // ...
    case .edit: // ...
    }
}
```

## Performance Checklist

- [ ] `lazy` for expensive computed properties
- [ ] `.lazy` for chained collection operations on large datasets
- [ ] `[weak self]` in closures to prevent retain cycles
- [ ] `struct` > `class` for value semantics
- [ ] `let` > `var` for immutability
- [ ] `Set` or `Dictionary` for O(1) lookups instead of `Array`
- [ ] Heavy operations off main thread (`@concurrent` or background Task)
- [ ] File sizes within recommended limits
- [ ] No force unwrapping (except `@IBOutlet`)
- [ ] No magic numbers -- use named constants
- [ ] No deep nesting -- use guard for early returns
