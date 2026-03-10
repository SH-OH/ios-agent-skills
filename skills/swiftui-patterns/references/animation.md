# Animation Patterns

Detailed reference for SwiftUI animations, transitions, and motion accessibility.

## Implicit Animations

Automatically animate changes to a value. The animation applies to all views that depend on the tracked value.

```swift
struct AnimatedItemList: View {
    let items: [Item]

    var body: some View {
        List(items) { item in
            ItemRow(item: item)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .move(edge: .trailing)),
                    removal: .opacity.combined(with: .move(edge: .leading))
                ))
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: items)
    }
}
```

## Explicit Animations (withAnimation)

Wrap state changes in `withAnimation` to control exactly which mutations trigger animations.

```swift
struct ExpandableCard: View {
    @State private var isExpanded = false

    var body: some View {
        VStack {
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text("Details")
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
            }

            if isExpanded {
                Text("Expanded content here")
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
```

## Matched Geometry Effect

Create hero-style transitions between views by sharing geometry identity.

```swift
struct ItemGridView: View {
    let items: [Item]
    @State private var selectedItem: Item?
    @Namespace private var animation

    var body: some View {
        ZStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))]) {
                    ForEach(items) { item in
                        ItemThumbnail(item: item)
                            .matchedGeometryEffect(id: item.id, in: animation)
                            .onTapGesture {
                                withAnimation(.spring(response: 0.4)) {
                                    selectedItem = item
                                }
                            }
                    }
                }
            }

            if let selected = selectedItem {
                ItemDetailView(item: selected)
                    .matchedGeometryEffect(id: selected.id, in: animation)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.4)) {
                            selectedItem = nil
                        }
                    }
            }
        }
    }
}
```

## Accessibility & Reduce Motion Support

Always respect the user's motion preferences.

```swift
struct AnimatedView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAnimating = false

    var body: some View {
        Circle()
            .scaleEffect(isAnimating ? 1.2 : 1.0)
            .animation(
                reduceMotion ? .none : .easeInOut(duration: 0.5).repeatForever(),
                value: isAnimating
            )
            .onAppear { isAnimating = true }
    }
}
```

### Conditional Animation Helper

```swift
extension View {
    func animateIfAllowed<V: Equatable>(
        _ animation: Animation?,
        value: V
    ) -> some View {
        self.modifier(ReduceMotionModifier(animation: animation, value: value))
    }
}

struct ReduceMotionModifier<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation?
    let value: V

    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? .none : animation, value: value)
    }
}
```

## Task Modifier Best Practices

### Auto-Cancellation with task(id:)

```swift
struct DataView: View {
    @State private var viewModel = DataViewModel()

    var body: some View {
        List(viewModel.items) { item in
            ItemRow(item: item)
        }
        // Cancels previous task when id changes
        .task(id: viewModel.filterID) {
            await viewModel.loadItems()
        }
        // Runs only once on first appear
        .task {
            await viewModel.loadInitialData()
        }
    }
}
```

### Task Priority

```swift
struct ImportantDataView: View {
    @State private var viewModel = DataViewModel()

    var body: some View {
        ContentView()
            .task(priority: .userInitiated) {
                await viewModel.loadUserRequestedData()
            }
            .task(priority: .background) {
                await viewModel.syncInBackground()
            }
    }
}
```

### Key Points

- `.task` automatically cancels when the view disappears -- no manual cleanup needed.
- `.task(id:)` cancels and restarts when the id value changes -- ideal for search or filter changes.
- Use `priority:` to indicate importance: `.userInitiated` for visible data, `.background` for sync.
- Inside a `.task`, always check `Task.isCancelled` before expensive operations after an `await`.
