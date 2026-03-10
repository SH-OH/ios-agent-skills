# Preview Rules

Rules and patterns for generating `#Preview` blocks in SwiftUI.

## #Preview Smart Generation Rules

When generating `#Preview` macro blocks, automatically embed the appropriate container based on code patterns.

### Auto-Embedding Rules

| Code Pattern | Auto-Embed Container |
|-------------|---------------------|
| `.navigation*`, `NavigationLink`, `.toolbar*` | `NavigationStack { ... }` |
| `.customizationBehavior`, `.navigationBarBackButtonHidden` | `NavigationStack { ... }` |
| `.listItemTint`, `.listRowBackground`, `.listRowSeparator` | `List { ... }` |
| View name has "Row" suffix (`UserRow`, `ItemRow`, etc.) | `List { ... }` |
| `Binding` / `@Binding` parameter | Use `@Previewable @State` |
| When list-type data is needed | Generate 5 sample items |
| `Image`, `CGImage`, or image types | Prefer static vars / globals |

## Examples

### NavigationStack Embedding

When the view uses `.toolbar`, `.navigationTitle`, or similar navigation modifiers:

```swift
#Preview {
    NavigationStack {
        SettingsView()
    }
}
```

### List Embedding

When the view name ends with "Row":

```swift
#Preview {
    List {
        UserRow(user: .preview)
        UserRow(user: .preview)
        UserRow(user: .preview)
    }
}
```

### @Binding Parameters

Use `@Previewable @State` to provide bindings:

```swift
#Preview {
    @Previewable @State var isOn = false
    ToggleCard(isOn: $isOn)
}
```

### Multiple Variants

Create named previews for different configurations:

```swift
#Preview("Default") {
    ProfileView(viewModel: .preview)
}

#Preview("Dark Mode") {
    ProfileView(viewModel: .preview)
        .preferredColorScheme(.dark)
}

#Preview("Large Text") {
    ProfileView(viewModel: .preview)
        .environment(\.dynamicTypeSize, .accessibility1)
}
```

## Legacy Preview Prohibition

```swift
// NEVER use PreviewProvider (legacy)
struct ProfileView_Previews: PreviewProvider {
    static var previews: some View { ... }
}

// ALWAYS use #Preview macro
#Preview { ProfileView(viewModel: .preview) }
```

## Preview Pattern with State Variants

Provide different app states for comprehensive preview coverage.

```swift
#Preview("Default State") {
    ItemListView()
        .environment(MockAppState.default)
}

#Preview("Loading State") {
    ItemListView()
        .environment(MockAppState.loading)
}

#Preview("Error State") {
    ItemListView()
        .environment(MockAppState.error)
}

#Preview("Dark Mode", traits: .sizeThatFitsLayout) {
    ItemRow(item: .mock)
        .preferredColorScheme(.dark)
}

#Preview("Large Text", traits: .sizeThatFitsLayout) {
    ItemRow(item: .mock)
        .environment(\.sizeCategory, .accessibilityExtraExtraLarge)
}
```

### Mock Helper Pattern

```swift
enum MockAppState {
    static var `default`: AppState {
        let state = AppState()
        state.user = .mock
        return state
    }

    static var loading: AppState {
        let state = AppState()
        state.isLoading = true
        return state
    }
}

extension User {
    static var mock: User {
        User(id: UUID(), name: "Test User", email: "test@example.com")
    }
}
```

## Accessibility Patterns

### VoiceOver Support

```swift
struct MarketCard: View {
    let market: Market

    var body: some View {
        VStack {
            Text(market.name)
            Text(market.formattedVolume)
            StatusBadge(status: market.status)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(market.name), volume \(market.formattedVolume), status \(market.status.rawValue)")
        .accessibilityHint("Double tap to view market details")
        .accessibilityAddTraits(.isButton)
    }
}
```

### Accessible Components

```swift
struct AccessibleButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
        }
        .accessibilityLabel(title)
        .accessibilityHint("Double tap to \(title.lowercased())")
        .accessibilityAddTraits(.isButton)
    }
}
```

### Dynamic Type Support

```swift
struct AdaptiveText: View {
    let title: String
    let subtitle: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize >= .accessibility1 {
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline)
            }
        } else {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(subtitle).font(.subheadline)
            }
        }
    }
}
```

### Scalable Metrics

```swift
struct ScalableText: View {
    let text: String
    @ScaledMetric(relativeTo: .body) private var iconSize = 20

    var body: some View {
        HStack {
            Image(systemName: "info.circle")
                .frame(width: iconSize, height: iconSize)

            Text(text)
                .font(.body)
                .minimumScaleFactor(0.8)
        }
    }
}
```

### Focus Management

```swift
struct LoginView: View {
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focusedField: Field?

    enum Field {
        case email
        case password
    }

    var body: some View {
        VStack {
            TextField("Email", text: $email)
                .focused($focusedField, equals: .email)
                .submitLabel(.next)
                .onSubmit {
                    focusedField = .password
                }

            SecureField("Password", text: $password)
                .focused($focusedField, equals: .password)
                .submitLabel(.done)
                .onSubmit {
                    submit()
                }
        }
        .onAppear {
            focusedField = .email
        }
    }

    private func submit() {
        focusedField = nil
        // Handle login
    }
}
```

### VoiceOver with Product Cards

```swift
struct ProductCard: View {
    let product: Product

    var body: some View {
        VStack(alignment: .leading) {
            AsyncImage(url: product.imageURL)
                .accessibilityHidden(true)

            Text(product.name)
                .font(.headline)

            Text(product.price, format: .currency(code: "USD"))
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(product.name), \(product.formattedPrice)")
        .accessibilityHint(product.isInStock ? "In stock" : "Out of stock")
    }
}
```
