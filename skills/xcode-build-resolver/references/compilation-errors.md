# Compilation Error Patterns

Common Swift compilation errors and their minimal-diff fixes.

## Pattern 1: Type Inference Failure

**Error:** `Cannot convert value of type 'X' to expected argument type 'Y'`

```swift
// ERROR
func display(text: String) { print(text) }
display(text: 42)

// FIX 1: Convert type
display(text: String(42))

// FIX 2: Change function signature if appropriate
func display(text: CustomStringConvertible) { print(text) }
```

**When this occurs:**
- Passing wrong type to a function parameter
- Assigning incompatible types
- Return type does not match function signature

**Minimal fix strategy:** Add explicit type conversion at the call site. Only change the function signature if multiple callers would benefit.

## Pattern 2: Optional Unwrapping Errors

**Error:** `Value of optional type 'X?' must be unwrapped to a value of type 'X'`

```swift
// ERROR
let name: String? = user.name
let uppercased = name.uppercased()

// FIX 1: Optional chaining (when result can be optional)
let uppercased = name?.uppercased()

// FIX 2: Guard statement (when you need non-optional)
guard let name = name else { return }
let uppercased = name.uppercased()

// FIX 3: Nil coalescing (when you have a sensible default)
let uppercased = (name ?? "").uppercased()

// FIX 4: if let binding (when only needed in a scope)
if let name = name {
    let uppercased = name.uppercased()
}
```

**Minimal fix strategy:** Use optional chaining (`?.`) if the surrounding code can handle an optional result. Use `guard let` when the rest of the function depends on the value. Use nil coalescing when a default makes sense.

## Pattern 3: Missing Protocol Conformance

**Error:** `Type 'X' does not conform to protocol 'Y'`

```swift
// ERROR
struct User: Codable {
    let id: UUID
    let name: String
    let avatar: UIImage // UIImage is not Codable
}

// FIX 1: Exclude non-conforming property
struct User: Codable {
    let id: UUID
    let name: String
    var avatar: UIImage?

    enum CodingKeys: String, CodingKey {
        case id, name
        // avatar excluded
    }
}

// FIX 2: Store raw data instead
struct User: Codable {
    let id: UUID
    let name: String
    let avatarData: Data?

    var avatar: UIImage? {
        avatarData.flatMap { UIImage(data: $0) }
    }
}
```

**Common protocol conformance issues:**
- `Codable` -- all stored properties must be Codable
- `Equatable` -- all stored properties must be Equatable (or implement `==` manually)
- `Hashable` -- all stored properties must be Hashable (or implement `hash(into:)` manually)
- `Sendable` -- class must be `final` with immutable or properly synchronized properties

**Minimal fix strategy:** Use `CodingKeys` to exclude problematic properties, or add a computed property backed by a conforming type.

## Pattern 4: Import/Module Errors

**Error:** `No such module 'SomeFramework'`

```swift
// FIX 1: Add to Package.swift
dependencies: [
    .package(url: "https://github.com/xxx/SomeFramework.git", from: "1.0.0")
],
targets: [
    .target(name: "MyApp", dependencies: ["SomeFramework"])
]

// FIX 2: Add to Podfile
pod 'SomeFramework', '~> 1.0'

// FIX 3: Check Build Phases > Link Binary With Libraries

// FIX 4: Clean and resolve dependencies
// SPM:
swift package resolve
// CocoaPods:
pod install --repo-update
```

**Checklist when module is not found:**

1. Is the dependency declared in `Package.swift` or `Podfile`?
2. Is the target listed as a dependency of the module that imports it?
3. Has `swift package resolve` or `pod install` been run?
4. For Xcode workspace projects, are you opening `.xcworkspace` (not `.xcodeproj`)?
5. Is the framework search path correct in Build Settings?

## Pattern 5: Type Mismatch

**Error:** `Cannot assign value of type 'X' to type 'Y'`

```swift
// ERROR
var tags: Set<String> = ["swift", "ios"]
tags = ["swiftui", "combine"] // Array literal, not Set

// FIX: Use explicit Set constructor
tags = Set(["swiftui", "combine"])
```

**Common type mismatches:**

| Actual | Expected | Fix |
|--------|----------|-----|
| `[T]` | `Set<T>` | `Set(array)` |
| `String` | `Int` | `Int(string) ?? 0` |
| `Int` | `Double` | `Double(intValue)` |
| `Data` | `String` | `String(data: data, encoding: .utf8)` |
| `URL` | `String` | `url.absoluteString` |
| `String` | `URL` | `URL(string: str)` (returns optional) |

**Minimal fix strategy:** Add an explicit conversion or initializer at the assignment site. Do not change the type of the variable unless it is newly introduced code.

## Pattern 6: Generic Constraints

**Error:** `Instance method 'X()' requires that 'T' conform to 'Y'`

```swift
// ERROR
func sortItems<Item>(items: [Item]) -> [Item] {
    return items.sorted() // requires Comparable
}

// FIX 1: Add constraint
func sortItems<Item: Comparable>(items: [Item]) -> [Item] {
    return items.sorted()
}

// FIX 2: Use closure for sorting (avoids adding constraint)
func sortItems<Item>(items: [Item], by areInOrder: (Item, Item) -> Bool) -> [Item] {
    return items.sorted(by: areInOrder)
}
```

**Common constraint requirements:**

| Method | Required Constraint |
|--------|-------------------|
| `sorted()` | `Comparable` |
| `==` operator | `Equatable` |
| `Set<T>` | `Hashable` |
| `Dictionary` key | `Hashable` |
| `Codable` encoding | `Codable` (all properties) |

**Minimal fix strategy:** Add the minimum constraint needed. Prefer adding a closure parameter over adding a protocol constraint if only one call site needs the behavior.

## Pattern 7: SwiftUI Property Wrapper Errors

**Error:** `Cannot use mutating member on immutable value: 'self' is immutable`

```swift
// ERROR: struct is immutable, cannot mutate 'count' directly
struct ContentView: View {
    var count = 0

    var body: some View {
        Button("Tap") {
            count += 1 // ERROR
        }
    }
}

// FIX: Use @State for local mutable state
struct ContentView: View {
    @State private var count = 0

    var body: some View {
        Button("Tap") {
            count += 1
        }
    }
}
```

**Property wrapper selection guide:**

| Scenario | Wrapper |
|----------|---------|
| Local value type state | `@State` |
| Reference to parent's state | `@Binding` |
| Observable object (pre-iOS 17) | `@StateObject` (owner), `@ObservedObject` (non-owner) |
| Observable class (iOS 17+) | `@State` (with `@Observable` class) |
| Environment value | `@Environment(\.keyPath)` |
| Environment object | `@EnvironmentObject` |
| SwiftData query | `@Query` |
| App Storage | `@AppStorage("key")` |
| Scene Storage | `@SceneStorage("key")` |
| Focus state | `@FocusState` |

**Common mistakes:**
- Using `@ObservedObject` when `@StateObject` is needed (object gets recreated on re-render)
- Using `@State` for reference types pre-iOS 17 (changes are not observed)
- Forgetting `private` on `@State` (it should always be private)
- Using `@Binding` when the parent does not own the state
