# State Management Patterns

Detailed reference for SwiftUI state management, dependency injection, navigation, and data loading patterns.

## Observable with Reducer

Predictable state management using an action-based reducer pattern with `@Observable`.

```swift
// State definition
struct MarketState {
    var markets: [Market] = []
    var selectedMarket: Market?
    var isLoading = false
    var error: Error?
}

// Actions
enum MarketAction {
    case setMarkets([Market])
    case selectMarket(Market)
    case setLoading(Bool)
    case setError(Error?)
}

// Reducer
func marketReducer(state: inout MarketState, action: MarketAction) {
    switch action {
    case .setMarkets(let markets):
        state.markets = markets
    case .selectMarket(let market):
        state.selectedMarket = market
    case .setLoading(let loading):
        state.isLoading = loading
    case .setError(let error):
        state.error = error
    }
}

// Observable store
@Observable
final class MarketStore {
    private(set) var state = MarketState()

    func dispatch(_ action: MarketAction) {
        marketReducer(state: &state, action: action)
    }

    func loadMarkets() async {
        dispatch(.setLoading(true))
        dispatch(.setError(nil))

        do {
            let markets = try await api.fetchMarkets()
            dispatch(.setMarkets(markets))
        } catch {
            dispatch(.setError(error))
        }

        dispatch(.setLoading(false))
    }
}

// Usage
struct MarketListView: View {
    @State private var store = MarketStore()

    var body: some View {
        List(store.state.markets) { market in
            MarketRow(market: market)
                .onTapGesture {
                    store.dispatch(.selectMarket(market))
                }
        }
        .task {
            await store.loadMarkets()
        }
    }
}
```

## Environment-Based Dependency Injection

Protocol-based DI using SwiftUI's Environment system for testability.

```swift
// Define dependencies
protocol MarketServiceProtocol {
    func fetchMarkets() async throws -> [Market]
}

struct MarketService: MarketServiceProtocol {
    func fetchMarkets() async throws -> [Market] {
        // Real implementation
    }
}

struct MockMarketService: MarketServiceProtocol {
    func fetchMarkets() async throws -> [Market] {
        [Market.preview]
    }
}

// Environment key
private struct MarketServiceKey: EnvironmentKey {
    static let defaultValue: any MarketServiceProtocol = MarketService()
}

extension EnvironmentValues {
    var marketService: any MarketServiceProtocol {
        get { self[MarketServiceKey.self] }
        set { self[MarketServiceKey.self] = newValue }
    }
}

// Usage
struct MarketListView: View {
    @Environment(\.marketService) private var marketService
    @State private var markets: [Market] = []

    var body: some View {
        List(markets) { market in
            MarketRow(market: market)
        }
        .task {
            markets = try? await marketService.fetchMarkets() ?? []
        }
    }
}

// Preview with mock
#Preview {
    MarketListView()
        .environment(\.marketService, MockMarketService())
}
```

## @Observable (iOS 17+)

Modern observation framework replacing `ObservableObject`.

```swift
import Observation

@Observable
final class AppState {
    var user: User?
    var isAuthenticated: Bool { user != nil }
    var settings = Settings()

    func logout() {
        user = nil
    }
}

// Usage in view (owner)
struct ContentView: View {
    @State private var appState = AppState()

    var body: some View {
        MainView()
            .environment(appState)
    }
}

// Usage in child view (reader)
struct ProfileView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if let user = appState.user {
            Text(user.name)
        }
    }
}
```

## @Bindable (iOS 17+)

Create bindings to `@Observable` properties for two-way data flow.

```swift
@Observable
final class ProfileViewModel {
    var name: String = ""
    var email: String = ""
    var isNotificationsEnabled: Bool = true
}

struct ProfileView: View {
    @Bindable var viewModel: ProfileViewModel

    var body: some View {
        Form {
            TextField("Name", text: $viewModel.name)
            TextField("Email", text: $viewModel.email)
            Toggle("Notifications", isOn: $viewModel.isNotificationsEnabled)
        }
    }
}
```

## TCA Pattern (The Composable Architecture)

Point-Free's architecture for composable, testable features.

```swift
import ComposableArchitecture

@Reducer
struct CounterFeature {
    @ObservableState
    struct State: Equatable {
        var count = 0
    }

    enum Action {
        case incrementTapped
        case decrementTapped
    }

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .incrementTapped:
                state.count += 1
                return .none
            case .decrementTapped:
                state.count -= 1
                return .none
            }
        }
    }
}

struct CounterView: View {
    let store: StoreOf<CounterFeature>

    var body: some View {
        HStack {
            Button("-") { store.send(.decrementTapped) }
            Text("\(store.count)")
            Button("+") { store.send(.incrementTapped) }
        }
    }
}
```

## Navigation Pattern

### NavigationStack (iOS 16+)

Type-safe, programmatic navigation with path-based routing.

```swift
enum Route: Hashable {
    case detail(Item)
    case settings
    case profile(userId: String)
}

struct ContentView: View {
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ListView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .detail(let item):
                        DetailView(item: item)
                    case .settings:
                        SettingsView()
                    case .profile(let userId):
                        ProfileView(userId: userId)
                    }
                }
        }
    }

    func navigate(to route: Route) {
        path.append(route)
    }

    func popToRoot() {
        path.removeLast(path.count)
    }
}
```

### Coordinator Pattern

UIKit-based coordinator for complex navigation flows.

```swift
@MainActor
protocol Coordinator: AnyObject {
    var navigationController: UINavigationController { get }
    func start()
}

@MainActor
final class AppCoordinator: Coordinator {
    let navigationController: UINavigationController
    private var childCoordinators: [Coordinator] = []

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    func start() {
        showHome()
    }

    private func showHome() {
        let viewModel = HomeViewModel()
        viewModel.onItemSelected = { [weak self] item in
            self?.showDetail(item)
        }
        let vc = HomeViewController(viewModel: viewModel)
        navigationController.pushViewController(vc, animated: true)
    }
}
```

## Loading State Pattern

Generic enum for representing async data states.

```swift
enum LoadingState<T> {
    case idle
    case loading
    case loaded(T)
    case failed(Error)

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    var value: T? {
        if case .loaded(let value) = self { return value }
        return nil
    }

    var error: Error? {
        if case .failed(let error) = self { return error }
        return nil
    }
}

// Generic container view
struct AsyncContentView<Content: View, T>: View {
    let state: LoadingState<T>
    let retryAction: () async -> Void
    @ViewBuilder let content: (T) -> Content

    var body: some View {
        switch state {
        case .idle:
            Color.clear
                .task { await retryAction() }
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let data):
            content(data)
        case .failed(let error):
            ContentUnavailableView {
                Label("Error", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error.localizedDescription)
            } actions: {
                Button("Retry") {
                    Task { await retryAction() }
                }
            }
        }
    }
}
```

### Task-Based Error Handling

```swift
struct ContentView: View {
    @State private var data: [Market]?
    @State private var error: Error?
    @State private var isLoading = false

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if let error {
                ErrorView(error: error) {
                    await loadData()
                }
            } else if let data {
                MarketListView(markets: data)
            }
        }
        .task {
            await loadData()
        }
    }

    private func loadData() async {
        isLoading = true
        error = nil

        do {
            data = try await api.fetchMarkets()
        } catch {
            self.error = error
        }

        isLoading = false
    }
}

struct ErrorView: View {
    let error: Error
    let retry: () async -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundColor(.red)

            Text("Something went wrong")
                .font(.headline)

            Text(error.localizedDescription)
                .font(.caption)
                .foregroundColor(.secondary)

            Button("Try Again") {
                Task { await retry() }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
```

## Pagination Pattern

### Pagination State

```swift
struct PaginationState<T: Identifiable> {
    var items: [T] = []
    var currentPage = 1
    var hasMorePages = true
    var isLoadingMore = false

    mutating func appendPage(_ newItems: [T], hasMore: Bool) {
        items.append(contentsOf: newItems)
        currentPage += 1
        hasMorePages = hasMore
        isLoadingMore = false
    }

    mutating func reset() {
        items = []
        currentPage = 1
        hasMorePages = true
        isLoadingMore = false
    }
}
```

### Paginated ViewModel

```swift
@MainActor
@Observable
final class PaginatedListViewModel {
    private(set) var pagination = PaginationState<Item>()
    private(set) var initialLoadState: LoadingState<Void> = .idle

    private let repository: ItemRepository
    private let pageSize = 20

    func loadInitialPage() async {
        guard case .idle = initialLoadState else { return }

        initialLoadState = .loading
        pagination.reset()

        do {
            let result = try await repository.fetchItems(page: 1, limit: pageSize)
            pagination.appendPage(result.items, hasMore: result.hasMore)
            initialLoadState = .loaded(())
        } catch {
            initialLoadState = .failed(error)
        }
    }

    func loadMoreIfNeeded(currentItem: Item) async {
        guard let index = pagination.items.firstIndex(where: { $0.id == currentItem.id }),
              index >= pagination.items.count - 5,
              pagination.hasMorePages,
              !pagination.isLoadingMore else {
            return
        }

        pagination.isLoadingMore = true

        do {
            let result = try await repository.fetchItems(
                page: pagination.currentPage + 1,
                limit: pageSize
            )
            pagination.appendPage(result.items, hasMore: result.hasMore)
        } catch {
            pagination.isLoadingMore = false
        }
    }
}
```

### Paginated List View

```swift
struct PaginatedListView: View {
    @State private var viewModel: PaginatedListViewModel

    var body: some View {
        AsyncContentView(
            state: viewModel.initialLoadState,
            retryAction: { await viewModel.loadInitialPage() }
        ) { _ in
            List {
                ForEach(viewModel.pagination.items) { item in
                    ItemRow(item: item)
                        .task {
                            await viewModel.loadMoreIfNeeded(currentItem: item)
                        }
                }

                if viewModel.pagination.isLoadingMore {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .listRowSeparator(.hidden)
                }
            }
            .refreshable {
                viewModel.initialLoadState = .idle
                await viewModel.loadInitialPage()
            }
        }
    }
}
```

## Memory Management

### Weak Self in Closures

```swift
final class TimerViewModel: ObservableObject {
    @Published var count = 0
    private var timer: Timer?

    func startTimer() {
        // Correct: weak self to avoid retain cycle
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.count += 1
        }
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    deinit {
        stopTimer()
    }
}
```

### Combine Memory Management

```swift
final class SearchViewModel: ObservableObject {
    @Published var searchText = ""
    @Published private(set) var results: [Item] = []

    private var cancellables = Set<AnyCancellable>()

    init() {
        $searchText
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] text in
                guard let self else { return }
                Task { await self.performSearch(text) }
            }
            .store(in: &cancellables)
    }

    deinit {
        cancellables.removeAll()
    }
}
```

### Task Cancellation

```swift
struct UserListView: View {
    @State private var viewModel = UserListViewModel()
    @State private var loadTask: Task<Void, Never>?

    var body: some View {
        List(viewModel.users) { user in
            UserRow(user: user)
        }
        .task {
            // .task auto-cancels when the view disappears
            await viewModel.loadUsers()
        }
        .refreshable {
            await viewModel.loadUsers()
        }
        .onDisappear {
            loadTask?.cancel()
        }
    }
}
```

### Debounce with Task (iOS 15+)

```swift
@Observable
final class SearchViewModel {
    var searchText = "" {
        didSet { debounceSearch() }
    }
    private(set) var results: [Item] = []

    private var searchTask: Task<Void, Never>?

    private func debounceSearch() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await performSearch(searchText)
        }
    }
}
```
