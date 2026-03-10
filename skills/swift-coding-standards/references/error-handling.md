# Error Handling

Comprehensive error handling patterns for Swift and iOS development.

## Strategy Selection

| Strategy | When to Use |
|----------|-------------|
| `throws` + `do-catch` | Default for recoverable errors with context |
| Typed throws (Swift 6+) | When callers need specific, known error types |
| `Result<T, E>` | Callback-based APIs, storing outcomes for later |
| `Optional` | Simple absence where error details are not needed |

## Result Type

Use `Result` when you need to store an outcome or work with callback-based APIs.

```swift
enum NetworkError: Error {
    case invalidURL
    case noData
    case decodingFailed(Error)
    case serverError(Int)
}

func fetchData(from urlString: String) async -> Result<Data, NetworkError> {
    guard let url = URL(string: urlString) else {
        return .failure(.invalidURL)
    }

    do {
        let (data, response) = try await URLSession.shared.data(from: url)

        guard let httpResponse = response as? HTTPURLResponse else {
            return .failure(.noData)
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            return .failure(.serverError(httpResponse.statusCode))
        }

        return .success(data)
    } catch {
        return .failure(.noData)
    }
}
```

### Callback-based Usage

```swift
func fetchData(completion: @escaping (Result<Data, NetworkError>) -> Void) {
    // ...
    completion(.success(data))
    // or
    completion(.failure(.noConnection))
}
```

## throws + do-catch (Recommended Default)

The primary error handling pattern. Define meaningful error types with `LocalizedError` conformance.

```swift
enum NetworkError: Error, LocalizedError {
    case invalidURL
    case noConnection
    case serverError(statusCode: Int)
    case decodingFailed(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL"
        case .noConnection: return "No internet connection"
        case .serverError(let code): return "Server error: \(code)"
        case .decodingFailed: return "Failed to decode response"
        }
    }
}

func fetchData(from urlString: String) async throws -> Data {
    guard let url = URL(string: urlString) else {
        throw NetworkError.invalidURL
    }

    let (data, response) = try await URLSession.shared.data(from: url)

    guard let httpResponse = response as? HTTPURLResponse else {
        throw NetworkError.serverError(statusCode: 0)
    }

    guard (200...299).contains(httpResponse.statusCode) else {
        throw NetworkError.serverError(statusCode: httpResponse.statusCode)
    }

    return data
}

// Caller with specific error handling
do {
    let data = try await fetchData(from: "https://api.example.com")
    // Process data
} catch let error as NetworkError {
    // Handle specific error
    logger.error("Network error: \(error.localizedDescription)")
} catch {
    // Handle unknown error
    logger.error("Unknown error: \(error)")
}
```

## Typed Throws (Swift 6+)

When you want compile-time guarantees about which errors a function can throw.

```swift
func parseJSON<T: Decodable>(_ data: Data) throws(DecodingError) -> T {
    try JSONDecoder().decode(T.self, from: data)
}

// Caller knows exactly what can be thrown
func loadMarkets() async throws -> [Market] {
    let result = await fetchData(from: API.marketsURL)

    switch result {
    case .success(let data):
        return try parseJSON(data)
    case .failure(let error):
        throw error
    }
}
```

## Optional for Simple Absence

When error details are not needed and absence is a valid outcome.

```swift
// When error details aren't needed
func findUser(by id: UUID) -> User? {
    users.first { $0.id == id }
}

// Safe unwrapping patterns
guard let url = URL(string: urlString) else {
    throw ValidationError.invalidURL
}

if let value = dictionary["key"] {
    // Use value
}
```

## Input Validation Patterns

### Validation Before Processing

```swift
struct CreateMarketRequest {
    let name: String
    let description: String
    let endDate: Date

    enum ValidationError: Error {
        case nameTooShort
        case nameTooLong
        case descriptionEmpty
        case endDateInPast
    }

    func validate() throws {
        guard name.count >= 1 else { throw ValidationError.nameTooShort }
        guard name.count <= 200 else { throw ValidationError.nameTooLong }
        guard !description.isEmpty else { throw ValidationError.descriptionEmpty }
        guard endDate > Date() else { throw ValidationError.endDateInPast }
    }
}

// Usage
func createMarket(_ request: CreateMarketRequest) async throws -> Market {
    try request.validate()
    return try await api.post("/markets", body: request)
}
```

### Codable with Validation

Validate data during decoding to catch invalid input early.

```swift
struct UserInput: Codable {
    let email: String
    let age: Int

    enum CodingKeys: String, CodingKey {
        case email, age
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        email = try container.decode(String.self, forKey: .email)
        guard email.contains("@") && email.contains(".") else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [CodingKeys.email],
                      debugDescription: "Invalid email format")
            )
        }

        age = try container.decode(Int.self, forKey: .age)
        guard (0...150).contains(age) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [CodingKeys.age],
                      debugDescription: "Age must be 0-150")
            )
        }
    }
}
```

### Property Wrapper Validation

Use property wrappers to enforce constraints declaratively.

```swift
@propertyWrapper
struct Clamped<Value: Comparable> {
    private var value: Value
    private let range: ClosedRange<Value>

    var wrappedValue: Value {
        get { value }
        set { value = min(max(range.lowerBound, newValue), range.upperBound) }
    }

    init(wrappedValue: Value, _ range: ClosedRange<Value>) {
        self.range = range
        self.value = min(max(range.lowerBound, wrappedValue), range.upperBound)
    }
}

struct Player {
    @Clamped(0...100) var health: Int = 100
    @Clamped(0...999) var score: Int = 0
}
```

### Property Wrapper Guidelines

```swift
// Appropriate: Apple-provided wrappers
@State, @Binding, @StateObject, @ObservedObject
@Published, @AppStorage, @SceneStorage
@Environment, @EnvironmentObject

// Appropriate: Abstracting repeated patterns
@Clamped(0...100) var health: Int
@UserDefault("key") var setting: Bool
@Injected var service: APIService

// Caution: No more than 3 stacked wrappers
@Trimmed @Lowercased @Validated var email: String  // Hurts readability

// Avoid: Over-engineering
@MyWrapper var x: Int  // Simple logic wrapped unnecessarily
```

### Validated Types (Compile-Time Safety)

Use the type system to make invalid states unrepresentable.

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

// Type system prevents invalid emails from being passed
func sendEmail(to email: Email) { }
```

## Centralized Error Handling

### Consistent API Response Structure

```swift
struct APIResponse<T: Decodable>: Decodable {
    let success: Bool
    let data: T?
    let error: String?
    let meta: ResponseMeta?
}

struct ResponseMeta: Decodable {
    let total: Int
    let page: Int
    let limit: Int
}

func fetchMarkets() async throws -> APIResponse<[Market]> {
    let data = try await networkClient.get("/api/markets")
    return try JSONDecoder().decode(APIResponse<[Market]>.self, from: data)
}
```

### Error Type Design Checklist

- [ ] Error types conform to `Error` and `LocalizedError`
- [ ] Associated values carry context (status codes, underlying errors)
- [ ] Error descriptions are user-facing where appropriate
- [ ] All `throws` functions have proper `do-catch` at the call site
- [ ] `async/await` error paths include Task cancellation handling
