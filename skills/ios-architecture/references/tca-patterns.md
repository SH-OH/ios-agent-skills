# TCA Patterns for iOS

Detailed patterns for The Composable Architecture (TCA) in Swift/SwiftUI applications using the `ComposableArchitecture` package.

---

## Core Concepts

TCA enforces a strict unidirectional data flow:

```
View -> Action -> Reducer -> State -> View
                     |
                     v
                   Effect -> Action (async feedback)
```

- **State**: A struct holding all data the feature needs
- **Action**: An enum of all possible events
- **Reducer**: A pure function transforming state in response to actions
- **Effect**: Side effects (network calls, timers) that produce actions

---

## @Reducer Pattern

The `@Reducer` macro defines a feature's state, actions, and logic in one cohesive unit.

```swift
import ComposableArchitecture

@Reducer
struct HomeFeature {
    @ObservableState
    struct State: Equatable {
        var items: [Item] = []
        var isLoading = false
        var errorMessage: String?
        @Presents var detail: DetailFeature.State?
    }

    enum Action {
        case onAppear
        case fetchItems
        case itemsResponse(Result<[Item], Error>)
        case itemTapped(Item)
        case detail(PresentationAction<DetailFeature.Action>)
    }

    @Dependency(\.itemClient) var itemClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .onAppear:
                guard state.items.isEmpty else { return .none }
                return .send(.fetchItems)

            case .fetchItems:
                state.isLoading = true
                state.errorMessage = nil
                return .run { send in
                    let result = await Result {
                        try await itemClient.fetchAll()
                    }
                    await send(.itemsResponse(result))
                }

            case .itemsResponse(.success(let items)):
                state.isLoading = false
                state.items = items
                return .none

            case .itemsResponse(.failure(let error)):
                state.isLoading = false
                state.errorMessage = error.localizedDescription
                return .none

            case .itemTapped(let item):
                state.detail = DetailFeature.State(item: item)
                return .none

            case .detail:
                return .none
            }
        }
        .ifLet(\.$detail, action: \.detail) {
            DetailFeature()
        }
    }
}
```

### Key Rules

- `@ObservableState` enables SwiftUI observation without `WithViewStore`
- Use `@Dependency` for injecting external services
- Return `.none` when no side effect is needed
- Use `.run` for async effects; `.send` for synchronous action dispatch
- Use `@Presents` and `.ifLet` for child feature presentation

---

## View with TCA Store

```swift
import ComposableArchitecture
import SwiftUI

struct HomeView: View {
    @Bindable var store: StoreOf<HomeFeature>

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Home")
                .onAppear { store.send(.onAppear) }
        }
        .sheet(item: $store.scope(state: \.detail, action: \.detail)) { detailStore in
            DetailView(store: detailStore)
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.isLoading && store.items.isEmpty {
            ProgressView()
        } else if let errorMessage = store.errorMessage, store.items.isEmpty {
            ContentUnavailableView(
                "Error",
                systemImage: "exclamationmark.triangle",
                description: Text(errorMessage)
            )
        } else if store.items.isEmpty {
            ContentUnavailableView.search
        } else {
            List(store.items) { item in
                Button(item.name) {
                    store.send(.itemTapped(item))
                }
            }
        }
    }
}
```

---

## Dependency Client Pattern

Define external dependencies as lightweight clients.

```swift
import ComposableArchitecture

// Client definition
@DependencyClient
struct ItemClient: Sendable {
    var fetchAll: @Sendable () async throws -> [Item]
    var fetch: @Sendable (_ id: Item.ID) async throws -> Item
    var save: @Sendable (_ item: Item) async throws -> Void
}

// Register with DependencyValues
extension ItemClient: DependencyKey {
    static let liveValue = ItemClient(
        fetchAll: {
            let (data, _) = try await URLSession.shared.data(from: Endpoint.items.url)
            return try JSONDecoder().decode([Item].self, from: data)
        },
        fetch: { id in
            let (data, _) = try await URLSession.shared.data(from: Endpoint.item(id).url)
            return try JSONDecoder().decode(Item.self, from: data)
        },
        save: { item in
            // POST request
        }
    )
}

extension DependencyValues {
    var itemClient: ItemClient {
        get { self[ItemClient.self] }
        set { self[ItemClient.self] = newValue }
    }
}
```

---

## Feature Composition

Compose child features into parent features for modular architecture.

```swift
@Reducer
struct AppFeature {
    @ObservableState
    struct State: Equatable {
        var tab = Tab.home
        var home = HomeFeature.State()
        var settings = SettingsFeature.State()

        enum Tab: Equatable {
            case home
            case settings
        }
    }

    enum Action {
        case tabChanged(State.Tab)
        case home(HomeFeature.Action)
        case settings(SettingsFeature.Action)
    }

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .tabChanged(let tab):
                state.tab = tab
                return .none
            case .home, .settings:
                return .none
            }
        }

        Scope(state: \.home, action: \.home) {
            HomeFeature()
        }

        Scope(state: \.settings, action: \.settings) {
            SettingsFeature()
        }
    }
}
```

### App View with Tab Composition

```swift
struct AppView: View {
    @Bindable var store: StoreOf<AppFeature>

    var body: some View {
        TabView(selection: $store.tab.sending(\.tabChanged)) {
            Tab("Home", systemImage: "house", value: .home) {
                HomeView(
                    store: store.scope(state: \.home, action: \.home)
                )
            }

            Tab("Settings", systemImage: "gear", value: .settings) {
                SettingsView(
                    store: store.scope(state: \.settings, action: \.settings)
                )
            }
        }
    }
}
```

---

## Coordinator / Router Pattern with TCA

For complex navigation flows, use a coordinator reducer.

```swift
@Reducer
struct HomeCoordinator {
    @ObservableState
    struct State: Equatable {
        var path = StackState<Path.State>()
        var home = HomeFeature.State()
    }

    enum Action {
        case home(HomeFeature.Action)
        case path(StackActionOf<Path>)
    }

    @Reducer
    enum Path {
        case detail(DetailFeature)
        case edit(EditFeature)
    }

    var body: some ReducerOf<Self> {
        Scope(state: \.home, action: \.home) {
            HomeFeature()
        }

        Reduce { state, action in
            switch action {
            case .home(.itemTapped(let item)):
                state.path.append(.detail(DetailFeature.State(item: item)))
                return .none

            case .path(.element(id: _, action: .detail(.editTapped(let item)))):
                state.path.append(.edit(EditFeature.State(item: item)))
                return .none

            case .path(.element(id: _, action: .edit(.saved))):
                state.path.removeLast()
                return .send(.home(.fetchItems))

            default:
                return .none
            }
        }
        .forEach(\.path, action: \.path)
    }
}
```

### Coordinator View

```swift
struct HomeCoordinatorView: View {
    @Bindable var store: StoreOf<HomeCoordinator>

    var body: some View {
        NavigationStack(path: $store.scope(state: \.path, action: \.path)) {
            HomeView(
                store: store.scope(state: \.home, action: \.home)
            )
        } destination: { store in
            switch store.case {
            case .detail(let detailStore):
                DetailView(store: detailStore)
            case .edit(let editStore):
                EditView(store: editStore)
            }
        }
    }
}
```

---

## Testing TCA Features

TCA provides a `TestStore` for deterministic, exhaustive testing.

```swift
import ComposableArchitecture
import Testing

@Suite
struct HomeFeatureTests {
    @Test
    func fetchItemsSuccess() async {
        let items = [Item(id: "1", name: "Test")]

        let store = TestStore(
            initialState: HomeFeature.State()
        ) {
            HomeFeature()
        } withDependencies: {
            $0.itemClient.fetchAll = { items }
        }

        await store.send(.fetchItems) {
            $0.isLoading = true
        }

        await store.receive(\.itemsResponse.success) {
            $0.isLoading = false
            $0.items = items
        }
    }

    @Test
    func fetchItemsFailure() async {
        let store = TestStore(
            initialState: HomeFeature.State()
        ) {
            HomeFeature()
        } withDependencies: {
            $0.itemClient.fetchAll = { throw APIError.noConnection }
        }

        await store.send(.fetchItems) {
            $0.isLoading = true
        }

        await store.receive(\.itemsResponse.failure) {
            $0.isLoading = false
            $0.errorMessage = APIError.noConnection.localizedDescription
        }
    }
}
```

---

## When to Choose TCA

| Factor | TCA Preferred | MVVM Preferred |
|--------|--------------|----------------|
| State complexity | High - many interdependent states | Low - isolated view states |
| Team size | Large - enforced consistency | Small - less boilerplate |
| Testing rigor | Exhaustive deterministic testing required | Standard unit testing sufficient |
| Navigation complexity | Deep, conditional navigation flows | Simple push/present flows |
| Side effects | Many async operations to coordinate | Straightforward API calls |
| Learning curve tolerance | Team can invest in learning | Need fast onboarding |
