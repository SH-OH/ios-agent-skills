# View Composition Patterns

Detailed reference for SwiftUI view composition, reusable components, and custom layout techniques.

## Basic Composition (Card Pattern)

```swift
// Component composition with @ViewBuilder
struct Card<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(radius: 2)
    }
}

struct CardHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .padding()
    }
}

struct CardBody<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding([.horizontal, .bottom])
    }
}

// Usage
Card {
    CardHeader(title: "Overview")
    CardBody {
        Text("Current status and metrics")
    }
}
```

## Compound Components with Environment

Share context between related components using EnvironmentKey.

```swift
struct TabsConfiguration {
    var activeTab: String
    var setActiveTab: (String) -> Void
}

private struct TabsConfigurationKey: EnvironmentKey {
    static let defaultValue: TabsConfiguration? = nil
}

extension EnvironmentValues {
    var tabsConfiguration: TabsConfiguration? {
        get { self[TabsConfigurationKey.self] }
        set { self[TabsConfigurationKey.self] = newValue }
    }
}

struct Tabs<Content: View>: View {
    @State private var activeTab: String
    let content: Content

    init(defaultTab: String, @ViewBuilder content: () -> Content) {
        self._activeTab = State(initialValue: defaultTab)
        self.content = content()
    }

    var body: some View {
        content
            .environment(\.tabsConfiguration, TabsConfiguration(
                activeTab: activeTab,
                setActiveTab: { activeTab = $0 }
            ))
    }
}

struct TabButton: View {
    let id: String
    let title: String
    @Environment(\.tabsConfiguration) private var config

    var body: some View {
        Button(title) {
            config?.setActiveTab(id)
        }
        .foregroundColor(config?.activeTab == id ? .accentColor : .secondary)
    }
}

// Usage
Tabs(defaultTab: "overview") {
    HStack {
        TabButton(id: "overview", title: "Overview")
        TabButton(id: "details", title: "Details")
    }
}
```

## ViewBuilder Closures (Render Props Pattern)

Generic data-loading view that separates data fetching from presentation.

```swift
struct DataLoader<T, Content: View, Loading: View, Failure: View>: View {
    let load: () async throws -> T
    @ViewBuilder let content: (T) -> Content
    @ViewBuilder let loading: () -> Loading
    @ViewBuilder let failure: (Error) -> Failure

    @State private var data: T?
    @State private var isLoading = true
    @State private var error: Error?

    var body: some View {
        Group {
            if isLoading {
                loading()
            } else if let error {
                failure(error)
            } else if let data {
                content(data)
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
            data = try await load()
        } catch {
            self.error = error
        }

        isLoading = false
    }
}

// Usage
DataLoader(
    load: { try await api.fetchItems() },
    content: { items in
        ItemListView(items: items)
    },
    loading: {
        ProgressView()
    },
    failure: { error in
        ErrorView(error: error)
    }
)
```

## Custom ViewModifier Pattern

```swift
struct CardStyle: ViewModifier {
    let cornerRadius: CGFloat
    let shadowRadius: CGFloat

    init(cornerRadius: CGFloat = 12, shadowRadius: CGFloat = 4) {
        self.cornerRadius = cornerRadius
        self.shadowRadius = shadowRadius
    }

    func body(content: Content) -> some View {
        content
            .background(.background)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .shadow(color: .black.opacity(0.1), radius: shadowRadius, y: 2)
    }
}

extension View {
    func cardStyle(cornerRadius: CGFloat = 12, shadowRadius: CGFloat = 4) -> some View {
        modifier(CardStyle(cornerRadius: cornerRadius, shadowRadius: shadowRadius))
    }
}

// Usage
Text("Styled content")
    .padding()
    .cardStyle()
```

## Conditional Modifier

```swift
extension View {
    @ViewBuilder
    func `if`<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }

    @ViewBuilder
    func ifLet<Value, Content: View>(_ value: Value?, transform: (Self, Value) -> Content) -> some View {
        if let value {
            transform(self, value)
        } else {
            self
        }
    }
}

// Usage
Text("Hello")
    .if(isHighlighted) { $0.foregroundStyle(.red) }
    .ifLet(backgroundColor) { view, color in view.background(color) }
```

## PreferenceKey Pattern

### Size Reader

```swift
struct SizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

extension View {
    func readSize(_ onChange: @escaping (CGSize) -> Void) -> some View {
        background(
            GeometryReader { geometry in
                Color.clear
                    .preference(key: SizePreferenceKey.self, value: geometry.size)
            }
        )
        .onPreferenceChange(SizePreferenceKey.self, perform: onChange)
    }
}
```

### Scroll Offset Reader

```swift
struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct ScrollOffsetModifier: ViewModifier {
    let coordinateSpace: String
    @Binding var offset: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .preference(
                            key: ScrollOffsetPreferenceKey.self,
                            value: proxy.frame(in: .named(coordinateSpace)).minY
                        )
                }
            )
            .onPreferenceChange(ScrollOffsetPreferenceKey.self) { offset = $0 }
    }
}
```

## Custom Container View

```swift
struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            content()
        }
        .padding()
        .cardStyle()
    }
}

// Usage
Card(title: "User Info") {
    Text("Name: John")
    Text("Email: john@example.com")
}
```

## Custom Layout (iOS 16+)

### FlowLayout (Tag Cloud)

```swift
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangeSubviews(proposal: proposal, subviews: subviews)

        for (index, placement) in result.placements.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + placement.x, y: bounds.minY + placement.y),
                proposal: .unspecified
            )
        }
    }

    private func arrangeSubviews(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, placements: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var placements: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)

            if currentX + size.width > maxWidth, currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }

            placements.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalHeight = currentY + lineHeight
        }

        return (CGSize(width: maxWidth, height: totalHeight), placements)
    }
}

// Usage
struct TagCloudView: View {
    let tags: [String]

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.blue.opacity(0.1))
                    .clipShape(Capsule())
            }
        }
    }
}
```

## ViewBuilder & Custom Containers

### Property Wrappers (Custom Hooks)

#### Toggle State

```swift
@propertyWrapper
struct Toggle: DynamicProperty {
    @State private var value: Bool

    init(wrappedValue: Bool = false) {
        self._value = State(initialValue: wrappedValue)
    }

    var wrappedValue: Bool {
        get { value }
        nonmutating set { value = newValue }
    }

    var projectedValue: Binding<Bool> {
        Binding(
            get: { value },
            set: { value = $0 }
        )
    }

    func toggle() {
        value.toggle()
    }
}

// Usage
struct ContentView: View {
    @Toggle var isOpen

    var body: some View {
        Button("Toggle: \(isOpen ? "Open" : "Closed")") {
            _isOpen.toggle()
        }
    }
}
```

#### Debounced Value

```swift
@propertyWrapper
struct Debounced<Value>: DynamicProperty {
    @State private var value: Value
    @State private var debouncedValue: Value
    private let delay: Duration

    init(wrappedValue: Value, delay: Duration = .milliseconds(500)) {
        self._value = State(initialValue: wrappedValue)
        self._debouncedValue = State(initialValue: wrappedValue)
        self.delay = delay
    }

    var wrappedValue: Value {
        get { value }
        nonmutating set { value = newValue }
    }

    var projectedValue: Value {
        debouncedValue
    }

    func update() {
        Task {
            try? await Task.sleep(for: delay)
            await MainActor.run {
                debouncedValue = value
            }
        }
    }
}

// Usage
struct SearchView: View {
    @Debounced var searchQuery = ""

    var body: some View {
        TextField("Search", text: $searchQuery)
            .onChange(of: searchQuery) {
                _searchQuery.update()
            }
            .onChange(of: $searchQuery) { query in
                performSearch(query: query)
            }
    }
}
```
