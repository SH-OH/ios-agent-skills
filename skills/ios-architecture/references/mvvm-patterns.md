# MVVM Patterns for iOS

Detailed patterns for Model-View-ViewModel architecture in Swift/SwiftUI applications.

---

## ViewModel Pattern

ViewModels manage view state and coordinate with services. Use `@Observable` (iOS 17+) for automatic observation.

```swift
import SwiftUI

@Observable
final class MarketListViewModel {
    // MARK: - State
    private(set) var markets: [Market] = []
    private(set) var isLoading = false
    private(set) var error: Error?

    // MARK: - Dependencies
    private let marketService: MarketServiceProtocol

    // MARK: - Init
    init(marketService: MarketServiceProtocol = MarketService()) {
        self.marketService = marketService
    }

    // MARK: - Actions
    @MainActor
    func loadMarkets() async {
        isLoading = true
        error = nil

        do {
            markets = try await marketService.fetchMarkets()
        } catch {
            self.error = error
        }

        isLoading = false
    }

    @MainActor
    func refresh() async {
        await loadMarkets()
    }
}
```

### Key Rules

- Mark mutable state as `private(set)` to enforce unidirectional data flow
- Use `@MainActor` on methods that update UI-bound state
- Inject dependencies via initializer for testability
- Use `defer` for cleanup in simple cases; explicit assignment for complex flows

---

## View Pattern

Views observe ViewModel state and delegate actions. Use `@State` to own the ViewModel lifecycle.

```swift
import SwiftUI

struct MarketListView: View {
    @State private var viewModel = MarketListViewModel()

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Markets")
                .task { await viewModel.loadMarkets() }
                .refreshable { await viewModel.refresh() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading && viewModel.markets.isEmpty {
            LoadingView()
        } else if let error = viewModel.error, viewModel.markets.isEmpty {
            ErrorView(error: error) {
                Task { await viewModel.loadMarkets() }
            }
        } else if viewModel.markets.isEmpty {
            EmptyStateView(
                title: "No Markets",
                message: "Check back later for new markets"
            )
        } else {
            marketList
        }
    }

    private var marketList: some View {
        List(viewModel.markets) { market in
            NavigationLink(value: market) {
                MarketRow(market: market)
            }
        }
        .navigationDestination(for: Market.self) { market in
            MarketDetailView(market: market)
        }
    }
}
```

### Key Rules

- Use `@ViewBuilder` for conditional view logic
- Use `.task` modifier for async work on appear (auto-cancelled on disappear)
- Handle all states: loading, error, empty, and content
- Keep `body` focused on layout; extract subviews for complexity

---

## Service Pattern

Services abstract network and data operations behind protocols.

```swift
protocol MarketServiceProtocol: Sendable {
    func fetchMarkets() async throws -> [Market]
    func getMarket(id: String) async throws -> Market
    func createMarket(_ request: CreateMarketRequest) async throws -> Market
}

final class MarketService: MarketServiceProtocol {
    private let apiClient: APIClientProtocol

    init(apiClient: APIClientProtocol = APIClient.shared) {
        self.apiClient = apiClient
    }

    func fetchMarkets() async throws -> [Market] {
        try await apiClient.get(endpoint: .markets)
    }

    func getMarket(id: String) async throws -> Market {
        try await apiClient.get(endpoint: .market(id: id))
    }

    func createMarket(_ request: CreateMarketRequest) async throws -> Market {
        try await apiClient.post(endpoint: .markets, body: request)
    }
}
```

### Key Rules

- Protocol conformance with `Sendable` for concurrency safety
- Delegate HTTP details to the API client
- One service per domain concept (Markets, Users, Auth, etc.)

---

## API Client Pattern

A generic HTTP client that handles request construction, execution, and decoding.

```swift
protocol APIClientProtocol: Sendable {
    func get<T: Decodable>(endpoint: Endpoint) async throws -> T
    func post<T: Decodable, U: Encodable>(endpoint: Endpoint, body: U) async throws -> T
}

final class APIClient: APIClientProtocol {
    static let shared = APIClient()

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init(session: URLSession = .shared) {
        self.session = session
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
    }

    func get<T: Decodable>(endpoint: Endpoint) async throws -> T {
        let request = try endpoint.urlRequest(method: "GET")
        return try await perform(request)
    }

    func post<T: Decodable, U: Encodable>(endpoint: Endpoint, body: U) async throws -> T {
        var request = try endpoint.urlRequest(method: "POST")
        request.httpBody = try encoder.encode(body)
        return try await perform(request)
    }

    private func perform<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw APIError.serverError(httpResponse.statusCode)
        }

        return try decoder.decode(T.self, from: data)
    }
}
```

---

## Environment-Based Dependency Injection

Use SwiftUI's `@Environment` to inject shared dependencies without tight coupling.

```swift
// Define observable app state
@Observable
final class AppState {
    var user: User?
    var settings: Settings = .default
}

// Inject at the root
@main
struct MyApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
        }
    }
}

// Consume in any child view
struct ProfileView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if let user = appState.user {
            UserProfileView(user: user)
        } else {
            LoginView()
        }
    }
}
```

### Custom Environment Keys

```swift
private struct MarketServiceKey: EnvironmentKey {
    static let defaultValue: MarketServiceProtocol = MarketService()
}

extension EnvironmentValues {
    var marketService: MarketServiceProtocol {
        get { self[MarketServiceKey.self] }
        set { self[MarketServiceKey.self] = newValue }
    }
}

// Usage in views
struct MarketView: View {
    @Environment(\.marketService) private var marketService
    // ...
}
```

---

## State Management

### @Observable (iOS 17+)

Preferred for ViewModels and shared state objects.

```swift
@Observable
final class CounterModel {
    var count = 0

    func increment() { count += 1 }
    func decrement() { count -= 1 }
}

struct CounterView: View {
    @State private var model = CounterModel()

    var body: some View {
        HStack {
            Button("-") { model.decrement() }
            Text("\(model.count)")
            Button("+") { model.increment() }
        }
    }
}
```

### @State and @Binding (Local View State)

Use `@State` for view-local state and `@Binding` to share write access with child views.

```swift
struct ParentView: View {
    @State private var isPresented = false

    var body: some View {
        Button("Show Sheet") { isPresented = true }
            .sheet(isPresented: $isPresented) {
                ChildView(isPresented: $isPresented)
            }
    }
}

struct ChildView: View {
    @Binding var isPresented: Bool

    var body: some View {
        Button("Dismiss") { isPresented = false }
    }
}
```

---

## View Composition

Build complex screens from small, focused subviews.

```swift
struct HomeView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HeaderSection()
                FeaturedContentSection()
                RecentActivitySection()
            }
            .padding()
        }
    }
}

// Each section is a focused, reusable component
struct HeaderSection: View {
    var body: some View {
        VStack(alignment: .leading) {
            Text("Welcome Back")
                .font(.largeTitle.bold())
            Text("Here's what's new today")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
```

### Extraction Guidelines

- Extract when a section exceeds ~20 lines
- Extract when a component is reused across screens
- Keep each subview focused on a single visual concept
- Pass only the data each subview needs (not the entire ViewModel)

---

## File Structure

```
ProjectName/
├── App/
│   ├── ProjectNameApp.swift         # App entry point
│   ├── AppDelegate.swift            # UIKit lifecycle (if needed)
│   └── DependencyContainer.swift    # DI container
│
├── Features/                        # Feature modules
│   ├── Markets/
│   │   ├── Views/
│   │   │   ├── MarketListView.swift
│   │   │   └── MarketDetailView.swift
│   │   ├── ViewModels/
│   │   │   ├── MarketListViewModel.swift
│   │   │   └── MarketDetailViewModel.swift
│   │   ├── Models/
│   │   │   └── Market.swift
│   │   └── Services/
│   │       └── MarketService.swift
│   │
│   ├── Auth/
│   │   ├── Views/
│   │   ├── ViewModels/
│   │   └── Services/
│   │
│   └── Settings/
│       ├── Views/
│       └── ViewModels/
│
├── Core/                            # Shared infrastructure
│   ├── Network/
│   │   ├── APIClient.swift
│   │   ├── APIError.swift
│   │   └── Endpoints.swift
│   ├── Storage/
│   │   ├── KeychainManager.swift
│   │   └── UserDefaultsManager.swift
│   └── Extensions/
│       ├── Date+Formatting.swift
│       └── View+Extensions.swift
│
├── UI/                              # Reusable UI components
│   ├── Components/
│   │   ├── LoadingView.swift
│   │   ├── ErrorView.swift
│   │   └── EmptyStateView.swift
│   └── Styles/
│       ├── ButtonStyles.swift
│       └── Colors.swift
│
├── Resources/
│   ├── Assets.xcassets
│   ├── Localizable.strings
│   └── Info.plist
│
└── Tests/
    ├── UnitTests/
    │   ├── Features/
    │   └── Core/
    └── UITests/
        └── Features/
```
