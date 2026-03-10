# Naming Conventions

Comprehensive naming rules for Swift and iOS development following Apple's API Design Guidelines.

## Apple Framework First Principle (CRITICAL)

Prefer Apple frameworks over third-party packages whenever possible.

### Framework Selection Priority

```
1. Apple Frameworks (Foundation, SwiftUI, Combine, etc.)
2. Apple Open Source (swift-algorithms, swift-collections, etc.)
3. Vetted third-party packages (only when necessary)
```

### Platform-Specific API Awareness

```swift
// Use official platform names
// iOS, iPadOS, macOS, watchOS, tvOS, visionOS

// Use platform-appropriate APIs
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
```

## Type Naming (PascalCase / UpperCamelCase)

All types -- structs, classes, enums, protocols, and typealiases -- use PascalCase.

```swift
// GOOD: Clear, descriptive type names
struct UserProfile { }
class NetworkManager { }
enum PaymentStatus { }
protocol DataFetching { }
typealias DataSource = Loadable & Identifiable & Hashable

// BAD: Unclear or abbreviated
struct UP { }
class NM { }
enum PS { }
```

### Protocol Naming

- Protocols describing **what something is** use nouns: `Collection`, `Sequence`
- Protocols describing **a capability** use `-able`, `-ible`, or `-ing` suffixes: `Fetchable`, `Codable`, `UserProviding`

```swift
protocol Loadable {
    associatedtype Output
    var isLoading: Bool { get }
    func load() async throws -> Output
}

protocol UserProviding {
    func currentUser() -> User?
}
```

### Enum Naming

Enum type names are PascalCase; cases are camelCase.

```swift
enum MarketStatus: String, Codable {
    case active
    case resolved
    case closed
}

enum NetworkError: Error {
    case invalidURL
    case noData
    case decodingFailed(Error)
    case serverError(Int)
}
```

### Strong Typing with Custom Types

```swift
// GOOD: Type-safe identifiers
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

// BAD: Using raw types everywhere
func getMarket(id: String) async throws -> [String: Any] { }
```

## Variable & Function Naming (camelCase / lowerCamelCase)

### Variable Names

Variables, constants, and properties use camelCase. Names should be descriptive and convey purpose.

```swift
// GOOD: Descriptive names
let marketSearchQuery = "election"
var isUserAuthenticated = true
let totalRevenue: Decimal = 1000

// BAD: Unclear names
let q = "election"
var flag = true
let x = 1000
```

### Function Names

Functions should be verb-based and read naturally at call sites.

```swift
// GOOD: Verb-based, reads naturally at call site
func fetchMarketData(for marketId: String) async throws -> Market { }
func calculateSimilarity(between first: [Double], and second: [Double]) -> Double { }
func isValidEmail(_ email: String) -> Bool { }

// Usage reads like English
let market = try await fetchMarketData(for: "market-123")
let score = calculateSimilarity(between: vectorA, and: vectorB)
if isValidEmail(input) { }

// BAD: Unclear or noun-only
func market(_ id: String) -> Market { }
func similarity(_ a: [Double], _ b: [Double]) -> Double { }
```

### Argument Labels

Use argument labels to make call sites read as grammatical English phrases. Omit the first argument label when the function name already describes the argument's role.

```swift
// Good argument labels
func move(from start: Point, to end: Point) { }
func insert(_ element: Element, at index: Int) { }
func removeAll(matching predicate: (Element) -> Bool) { }

// Usage
move(from: origin, to: destination)
insert(newItem, at: 0)
removeAll(matching: { $0.isExpired })
```

## Boolean Naming

Booleans should read as assertions using prefixes like `is`, `has`, `can`, `should`.

```swift
// GOOD: Reads as assertion
var isLoading = false
var hasCompletedOnboarding = true
var canSubmitForm = false
var shouldShowAlert = true

// BAD: Unclear intent
var loading = false
var onboarding = true
var submit = false
```

## File Naming Conventions

### Standard Suffixes

```
Views/MarketListView.swift            # Views suffix
ViewModels/MarketListViewModel.swift   # ViewModel suffix
Models/Market.swift                    # Model (no suffix)
Services/MarketService.swift           # Service suffix
UseCases/FetchMarketsUseCase.swift     # UseCase suffix
```

### Extensions

Use `Type+Category` naming for extension files.

```
Extensions/Date+Formatting.swift
Extensions/String+Extensions.swift
Extensions/View+CardStyle.swift
```

### One Major Type Per File

Each file should contain one primary type. Small helper types closely related to the primary type may be included in the same file.

## Constants

Constants use camelCase (not SCREAMING_SNAKE_CASE). Group related constants in a caseless enum.

```swift
// GOOD: Named constants in caseless enum
private enum Constants {
    static let maxRetries = 3
    static let debounceDelay: TimeInterval = 0.5
    static let defaultPageSize = 20
}

// BAD: Magic numbers scattered in code
if retryCount > 3 { }
DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { }
```

## API Design Guidelines Summary

### Clarity Over Brevity

```swift
// GOOD: Clear at the point of use
func remove(at index: Int) -> Element
func insert(_ newElement: Element, at index: Int)

// BAD: Too terse
func remove(_ i: Int) -> Element
func insert(_ e: Element, _ i: Int)
```

### Document Complexity

If the behavior of a method is not immediately obvious, document it.

```swift
/// Searches markets using semantic similarity.
///
/// - Parameters:
///   - query: Natural language search query
///   - limit: Maximum number of results (default: 10)
/// - Returns: Array of markets sorted by similarity score
/// - Throws: `NetworkError` if API fails, `DecodingError` if response invalid
func searchMarkets(query: String, limit: Int = 10) async throws -> [Market] { }
```

### Comments: Explain WHY, Not WHAT

```swift
// GOOD: Explains reasoning
// Use exponential backoff to avoid overwhelming the API during outages
let delay = min(pow(2.0, Double(retryCount)) * 1000, 30000)

// Deliberately using mutation here for performance with large arrays
items.append(contentsOf: newItems)

// BAD: States the obvious
// Increment counter by 1
count += 1
```
