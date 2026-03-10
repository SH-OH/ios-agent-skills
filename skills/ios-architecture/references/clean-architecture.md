# Clean Architecture for iOS

Detailed patterns for Clean Architecture in Swift/SwiftUI applications, covering layered design, data flow, concurrency, and navigation.

---

## Layer Diagram

```
┌─────────────────────────────────────────────────────────┐
│                   Presentation Layer                    │
│                                                         │
│  Views (SwiftUI)    ViewModels (@Observable)            │
│  Coordinators       UI State                            │
│                                                         │
│  Depends on: Domain Layer                               │
├─────────────────────────────────────────────────────────┤
│                     Domain Layer                        │
│                                                         │
│  Entities           Use Cases                           │
│  Repository         Error Types                         │
│  Protocols                                              │
│                                                         │
│  Depends on: Nothing (pure Swift, no framework imports) │
├─────────────────────────────────────────────────────────┤
│                      Data Layer                         │
│                                                         │
│  Repository Impls   Remote Data Sources                 │
│  Local Data Sources  DTOs / Mappers                     │
│  API Client         Cache                               │
│                                                         │
│  Depends on: Domain Layer (implements its protocols)    │
└─────────────────────────────────────────────────────────┘
```

### Dependency Rule

Dependencies point inward only: **Presentation -> Domain <- Data**

- The Domain layer has zero external dependencies
- Presentation depends on Domain (uses UseCases and Entities)
- Data depends on Domain (implements Repository protocols)
- Data and Presentation never depend on each other

---

## Repository Pattern

### Protocol (Domain Layer)

```swift
// Domain/Repositories/ItemRepositoryProtocol.swift
protocol ItemRepositoryProtocol: Sendable {
    func fetchAll() async throws -> [Item]
    func fetch(id: String) async throws -> Item
    func save(_ item: Item) async throws
    func delete(id: String) async throws
}
```

### Implementation (Data Layer)

```swift
// Data/Repositories/ItemRepository.swift
final class ItemRepository: ItemRepositoryProtocol {
    private let remoteDataSource: RemoteItemDataSourceProtocol
    private let localDataSource: LocalItemDataSourceProtocol

    init(
        remoteDataSource: RemoteItemDataSourceProtocol,
        localDataSource: LocalItemDataSourceProtocol
    ) {
        self.remoteDataSource = remoteDataSource
        self.localDataSource = localDataSource
    }

    func fetchAll() async throws -> [Item] {
        do {
            let dtos = try await remoteDataSource.fetchItems()
            let items = dtos.map { $0.toDomain() }
            try await localDataSource.saveItems(items)
            return items
        } catch {
            // Fallback to local cache on network failure
            let cached = try await localDataSource.fetchItems()
            if cached.isEmpty { throw error }
            return cached
        }
    }

    func fetch(id: String) async throws -> Item {
        let dto = try await remoteDataSource.fetchItem(id: id)
        return dto.toDomain()
    }

    func save(_ item: Item) async throws {
        let dto = ItemDTO(from: item)
        try await remoteDataSource.saveItem(dto)
        try await localDataSource.saveItem(item)
    }

    func delete(id: String) async throws {
        try await remoteDataSource.deleteItem(id: id)
        try await localDataSource.deleteItem(id: id)
    }
}
```

### Data Source Protocols

```swift
// Data/DataSources/RemoteItemDataSourceProtocol.swift
protocol RemoteItemDataSourceProtocol: Sendable {
    func fetchItems() async throws -> [ItemDTO]
    func fetchItem(id: String) async throws -> ItemDTO
    func saveItem(_ dto: ItemDTO) async throws
    func deleteItem(id: String) async throws
}

// Data/DataSources/LocalItemDataSourceProtocol.swift
protocol LocalItemDataSourceProtocol: Sendable {
    func fetchItems() async throws -> [Item]
    func saveItems(_ items: [Item]) async throws
    func saveItem(_ item: Item) async throws
    func deleteItem(id: String) async throws
}
```

---

## UseCase Pattern

UseCases encapsulate a single business operation. They coordinate between repositories and apply domain rules.

### Simple UseCase

```swift
// Domain/UseCases/FetchItemsUseCase.swift
protocol FetchItemsUseCaseProtocol: Sendable {
    func execute() async throws -> [Item]
}

final class FetchItemsUseCase: FetchItemsUseCaseProtocol {
    private let repository: ItemRepositoryProtocol

    init(repository: ItemRepositoryProtocol) {
        self.repository = repository
    }

    func execute() async throws -> [Item] {
        let items = try await repository.fetchAll()
        return items.sorted { $0.createdAt > $1.createdAt }
    }
}
```

### UseCase with Multiple Repositories

```swift
// Domain/UseCases/CreateOrderUseCase.swift
protocol CreateOrderUseCaseProtocol: Sendable {
    func execute(items: [CartItem]) async throws -> Order
}

final class CreateOrderUseCase: CreateOrderUseCaseProtocol {
    private let orderRepository: OrderRepositoryProtocol
    private let inventoryRepository: InventoryRepositoryProtocol
    private let paymentRepository: PaymentRepositoryProtocol

    init(
        orderRepository: OrderRepositoryProtocol,
        inventoryRepository: InventoryRepositoryProtocol,
        paymentRepository: PaymentRepositoryProtocol
    ) {
        self.orderRepository = orderRepository
        self.inventoryRepository = inventoryRepository
        self.paymentRepository = paymentRepository
    }

    func execute(items: [CartItem]) async throws -> Order {
        // 1. Validate inventory
        for item in items {
            let available = try await inventoryRepository.checkAvailability(itemId: item.id)
            guard available >= item.quantity else {
                throw OrderError.insufficientInventory(itemId: item.id)
            }
        }

        // 2. Calculate total
        let total = items.reduce(0) { $0 + $1.price * Decimal($1.quantity) }

        // 3. Process payment
        let payment = try await paymentRepository.charge(amount: total)

        // 4. Create order
        let order = try await orderRepository.create(
            items: items,
            paymentId: payment.id,
            total: total
        )

        return order
    }
}
```

---

## DTO / Entity Mapping

Keep network models (DTOs) separate from domain models (Entities).

### DTO (Data Layer)

```swift
// Data/DTOs/ItemDTO.swift
struct ItemDTO: Codable {
    let id: String
    let name: String
    let description: String?
    let price: Double
    let createdAt: String
    let updatedAt: String?
    let categoryId: String

    func toDomain() -> Item {
        Item(
            id: id,
            name: name,
            description: description ?? "",
            price: Decimal(price),
            createdAt: ISO8601DateFormatter().date(from: createdAt) ?? .now,
            updatedAt: updatedAt.flatMap { ISO8601DateFormatter().date(from: $0) },
            categoryId: categoryId
        )
    }

    init(from entity: Item) {
        self.id = entity.id
        self.name = entity.name
        self.description = entity.description
        self.price = NSDecimalNumber(decimal: entity.price).doubleValue
        self.createdAt = ISO8601DateFormatter().string(from: entity.createdAt)
        self.updatedAt = entity.updatedAt.map { ISO8601DateFormatter().string(from: $0) }
        self.categoryId = entity.categoryId
    }
}
```

### Entity (Domain Layer)

```swift
// Domain/Entities/Item.swift
struct Item: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let description: String
    let price: Decimal
    let createdAt: Date
    let updatedAt: Date?
    let categoryId: String
}
```

### Key Rules

- DTOs are `Codable`, Entities are not (unless needed for local storage)
- Mapping logic lives on the DTO (`toDomain()`, `init(from:)`)
- Entities use Swift types (`Decimal`, `Date`); DTOs use API types (`Double`, `String`)
- Domain layer never imports `Foundation` networking types

---

## Concurrency Patterns

### async/await

Use structured concurrency for sequential and parallel work.

```swift
// Sequential
func fetchUserProfile() async throws -> UserProfile {
    let user = try await userRepository.fetch()
    let preferences = try await preferencesRepository.fetch(userId: user.id)
    return UserProfile(user: user, preferences: preferences)
}

// Parallel with async let
func fetchDashboard() async throws -> Dashboard {
    async let items = itemRepository.fetchAll()
    async let stats = statsRepository.fetchCurrent()
    async let notifications = notificationRepository.fetchUnread()

    return try await Dashboard(
        items: items,
        stats: stats,
        notifications: notifications
    )
}
```

### Actor for State Isolation

Use actors to protect shared mutable state from data races.

```swift
actor ImageCache {
    private var cache: [URL: Data] = [:]
    private var inFlightRequests: [URL: Task<Data, Error>] = [:]

    func data(for url: URL) async throws -> Data {
        // Return cached data if available
        if let cached = cache[url] {
            return cached
        }

        // Coalesce concurrent requests for the same URL
        if let inFlight = inFlightRequests[url] {
            return try await inFlight.value
        }

        let task = Task {
            let (data, _) = try await URLSession.shared.data(from: url)
            return data
        }

        inFlightRequests[url] = task

        do {
            let data = try await task.value
            cache[url] = data
            inFlightRequests[url] = nil
            return data
        } catch {
            inFlightRequests[url] = nil
            throw error
        }
    }

    func clear() {
        cache.removeAll()
    }
}
```

### @MainActor for UI Updates

Guarantee UI state changes execute on the main thread.

```swift
@Observable
final class ProfileViewModel {
    private(set) var user: User?
    private(set) var isLoading = false
    private(set) var error: Error?

    private let fetchProfileUseCase: FetchProfileUseCaseProtocol

    init(fetchProfileUseCase: FetchProfileUseCaseProtocol) {
        self.fetchProfileUseCase = fetchProfileUseCase
    }

    @MainActor
    func loadProfile() async {
        isLoading = true
        error = nil

        do {
            user = try await fetchProfileUseCase.execute()
        } catch {
            self.error = error
        }

        isLoading = false
    }
}
```

### Task Cancellation

Always handle cancellation for long-running or user-interruptible operations.

```swift
@MainActor
func search(query: String) async {
    searchTask?.cancel()

    searchTask = Task {
        // Debounce
        try await Task.sleep(for: .milliseconds(300))
        try Task.checkCancellation()

        let results = try await searchUseCase.execute(query: query)
        try Task.checkCancellation()

        self.results = results
    }
}
```

---

## Deep Link Handling

### DeepLink Enum

```swift
enum DeepLink: Equatable {
    case item(id: String)
    case category(id: String)
    case settings
    case profile(userId: String)

    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let host = components.host else {
            return nil
        }

        let pathComponents = components.path
            .split(separator: "/")
            .map(String.init)

        switch host {
        case "item":
            guard let id = pathComponents.first else { return nil }
            self = .item(id: id)
        case "category":
            guard let id = pathComponents.first else { return nil }
            self = .category(id: id)
        case "settings":
            self = .settings
        case "profile":
            guard let id = pathComponents.first else { return nil }
            self = .profile(userId: id)
        default:
            return nil
        }
    }
}
```

### Router Integration

```swift
@Observable
final class AppRouter {
    var path = NavigationPath()
    var selectedTab: Tab = .home

    func handle(_ deepLink: DeepLink) {
        // Reset navigation to root
        path = NavigationPath()

        switch deepLink {
        case .item(let id):
            selectedTab = .home
            path.append(Destination.itemDetail(id: id))

        case .category(let id):
            selectedTab = .home
            path.append(Destination.category(id: id))

        case .settings:
            selectedTab = .settings

        case .profile(let userId):
            selectedTab = .profile
            path.append(Destination.profile(userId: userId))
        }
    }
}

// In App entry point
@main
struct MyApp: App {
    @State private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(router)
                .onOpenURL { url in
                    if let deepLink = DeepLink(url: url) {
                        router.handle(deepLink)
                    }
                }
        }
    }
}
```

---

## Dependency Injection Container

A centralized container for assembling and providing dependencies.

```swift
@Observable
final class DependencyContainer {
    // MARK: - Data Sources
    private lazy var remoteItemDataSource: RemoteItemDataSourceProtocol = {
        RemoteItemDataSource(apiClient: apiClient)
    }()

    private lazy var localItemDataSource: LocalItemDataSourceProtocol = {
        LocalItemDataSource()
    }()

    // MARK: - Repositories
    private lazy var itemRepository: ItemRepositoryProtocol = {
        ItemRepository(
            remoteDataSource: remoteItemDataSource,
            localDataSource: localItemDataSource
        )
    }()

    // MARK: - Use Cases
    func makeFetchItemsUseCase() -> FetchItemsUseCaseProtocol {
        FetchItemsUseCase(repository: itemRepository)
    }

    // MARK: - ViewModels
    func makeItemListViewModel() -> ItemListViewModel {
        ItemListViewModel(
            fetchItemsUseCase: makeFetchItemsUseCase()
        )
    }

    // MARK: - Infrastructure
    private lazy var apiClient: APIClientProtocol = {
        APIClient()
    }()
}
```

---

## Clean Architecture File Structure

```
MyApp/
├── App/
│   ├── MyApp.swift
│   ├── AppDelegate.swift
│   └── DependencyContainer.swift
│
├── Domain/
│   ├── Entities/
│   │   ├── Item.swift
│   │   ├── User.swift
│   │   └── Order.swift
│   ├── UseCases/
│   │   ├── FetchItemsUseCase.swift
│   │   ├── CreateOrderUseCase.swift
│   │   └── Protocols/
│   │       ├── FetchItemsUseCaseProtocol.swift
│   │       └── CreateOrderUseCaseProtocol.swift
│   ├── Repositories/
│   │   ├── ItemRepositoryProtocol.swift
│   │   ├── OrderRepositoryProtocol.swift
│   │   └── UserRepositoryProtocol.swift
│   └── Errors/
│       ├── DomainError.swift
│       └── OrderError.swift
│
├── Data/
│   ├── Repositories/
│   │   ├── ItemRepository.swift
│   │   ├── OrderRepository.swift
│   │   └── UserRepository.swift
│   ├── DataSources/
│   │   ├── Remote/
│   │   │   ├── RemoteItemDataSource.swift
│   │   │   └── RemoteOrderDataSource.swift
│   │   └── Local/
│   │       ├── LocalItemDataSource.swift
│   │       └── LocalOrderDataSource.swift
│   ├── DTOs/
│   │   ├── ItemDTO.swift
│   │   ├── OrderDTO.swift
│   │   └── UserDTO.swift
│   └── Network/
│       ├── APIClient.swift
│       ├── APIError.swift
│       └── Endpoints.swift
│
├── Features/
│   ├── Home/
│   │   ├── HomeView.swift
│   │   ├── HomeViewModel.swift
│   │   └── Components/
│   └── Settings/
│       ├── SettingsView.swift
│       └── SettingsViewModel.swift
│
├── Core/
│   ├── DI/
│   ├── Extensions/
│   └── Utilities/
│
└── Resources/
    ├── Assets.xcassets
    └── Localizable.strings
```
