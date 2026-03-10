# Cascading Verification

When code changes modify shared interfaces, types, or contracts, all dependent code must be verified for correctness. This reference covers verification scenarios, tool commands, code quality checks, best practices, and specialized review areas.

## Verification Scenarios

### 1. Enum Case Added, Deleted, or Changed

When an enum case is modified, verify all switch statements handle the change.

- Search for all `switch` statements on the enum and confirm exhaustive handling.
- Check that `default` cases are intentional and not masking unhandled new cases.
- Verify exhaustive switch compile errors are resolved, not suppressed with `@unknown default`.

```bash
# Find all uses of the enum case
grep -r "\.caseName" --include="*.swift"

# Find all switch statements on the enum type
grep -r "switch.*enumVariable" --include="*.swift"
```

### 2. Protocol Requirement Changed

When a protocol adds, removes, or changes a requirement, verify all conforming types.

- Search for all types conforming to the protocol and confirm they are updated.
- Check for default implementations in extensions that may conflict with new requirements.
- Verify that protocol composition (`Protocol1 & Protocol2`) call sites still compile.

```bash
# Find all types conforming to the protocol
grep -r ": ProtocolName" --include="*.swift"
grep -r "extension.*: ProtocolName" --include="*.swift"

# Find protocol usage in function signatures
grep -r "ProtocolName" --include="*.swift"
```

### 3. Function Signature Changed

When parameters are added, removed, renamed, or have their types changed, verify all call sites.

- Search for all invocations of the function and confirm they pass correct arguments.
- Even if a new parameter has a default value, verify the default is appropriate at each call site.
- Check for function references used as closures (e.g., passed to `map`, `filter`, or stored in variables).

```bash
# Find all call sites of the function
grep -r "functionName" --include="*.swift"

# Find function references used as closures
grep -r "\.functionName" --include="*.swift"
```

### 4. Property Added or Deleted

When a stored property changes, verify all dependent code paths.

- Check `init` methods -- new properties need initialization; removed properties must be deleted from initializers.
- Verify `Codable` conformance -- automatic synthesis includes all stored properties. A new property without a `CodingKey` or default value will break decoding.
- Verify `Equatable` / `Hashable` conformance -- automatic synthesis includes all stored properties. Confirm this is the desired behavior.
- Check Builder or Factory patterns that construct the type.

```bash
# Find all initializer calls
grep -r "TypeName(" --include="*.swift"

# Find Codable usage
grep -r "JSONDecoder\|JSONEncoder\|CodingKey" --include="*.swift"
```

### 5. File Added or Deleted

When files are added or removed from the project, verify the module dependency graph.

- Check that `import` statements referencing removed modules or files are updated.
- Verify the module dependency graph is not broken (circular dependencies, missing imports).
- For SPM packages, verify `Package.swift` targets and dependencies are updated.
- For Xcode projects, verify the file is added to the correct target membership.

```bash
# Find import statements for the module
grep -r "import ModuleName" --include="*.swift"

# Find references to types that were in the removed file
grep -r "RemovedTypeName" --include="*.swift"
```

## Code Quality Checks

### Swift Style

Review code for adherence to Swift idioms and style conventions.

- [ ] **No force unwrapping without safety** -- `!` must be preceded by a guard/if-let, or used only in contexts where nil is provably impossible (e.g., static resources).
- [ ] **No misused implicitly unwrapped optionals (IUO)** -- IUOs (`Type!`) should only be used for `@IBOutlet` or late-initialized properties set before first access. Never for general-purpose optionals.
- [ ] **Functions under 40 lines** -- Long functions should be decomposed into focused helper methods.
- [ ] **Files under 500 lines** -- Large files suggest the type has too many responsibilities. Consider extracting types or extensions into separate files.
- [ ] **Nesting depth under 4 levels** -- Deep nesting reduces readability. Use early returns (guard), extract methods, or restructure control flow.
- [ ] **Access control applied** -- Default to `private`. Only expose what is needed. Prefer `private` over `fileprivate`, `internal` over `public`.
- [ ] **Naming follows Swift API Design Guidelines** -- Names should be clear at the point of use. Avoid abbreviations. Method names read grammatically when called.
- [ ] **Consistent code formatting** -- Indentation, brace placement, and spacing should be consistent throughout the file and project.

### Memory Management

Review code for memory lifecycle correctness.

- [ ] **`[weak self]` in escaping closures** -- Closures stored by another object or passed to async APIs must capture `self` weakly to prevent retain cycles.
- [ ] **Delegates declared as `weak`** -- Delegate properties must be `weak var` to avoid ownership cycles.
- [ ] **NotificationCenter observers removed** -- Observers added with `addObserver` (non-block variant) must be removed in `deinit`. Block-based observers return a token that must be stored and removed.
- [ ] **Timers invalidated on deinit** -- `Timer.scheduledTimer` retains its target. Invalidate in `deinit` or use `Timer.publish` in Combine.
- [ ] **URLSession tasks cancelled when no longer needed** -- Ongoing network requests should be cancelled when the initiating view or ViewModel is deallocated.
- [ ] **No strong references in nested closures** -- A closure inside another closure can re-capture `self` strongly. Verify the full closure chain.

### Error Handling

Review code for robust error handling.

- [ ] **No empty catch blocks** -- Every `catch` must log, display, or propagate the error. Silently swallowing errors hides bugs.
- [ ] **`try!` and `try?` justified** -- `try!` should only be used for operations that are provably infallible (e.g., regex compilation with a literal). `try?` must not silently discard errors the user should see.
- [ ] **Errors not swallowed silently** -- Avoid patterns where errors are caught and ignored. At minimum, log the error.
- [ ] **Error propagation correct** -- Functions that can fail should throw or return `Result`. Do not convert errors to optionals unless the caller truly does not need the error details.
- [ ] **Failable initializers document failure reasons** -- If `init?` returns `nil`, callers must be able to understand why. Add documentation or use a throwing initializer with descriptive errors.

## Best Practices

### Swift API Design Guidelines

- [ ] **Type names use UpperCamelCase** -- `UserProfile`, `NetworkService`, `ContentView`.
- [ ] **Variables and functions use lowerCamelCase** -- `fetchUserProfile()`, `userProfile`, `maxRetryCount`.
- [ ] **Boolean properties read as assertions** -- `isEmpty`, `isEnabled`, `hasCompleted`, `canDelete`.
- [ ] **Factory methods start with `make`** -- `makeUserProfile()`, `makeConfiguration()`.
- [ ] **Protocols named with capability suffix** -- `-able` (`Fetchable`), `-ible` (`Convertible`), `-ing` (`Loading`), or a noun describing the role (`UserProviding`).
- [ ] **Acronyms use uniform case** -- `URL` (not `Url`), `HTTP` (not `Http`), `userID` (not `userId`).

### SwiftUI Conventions

- [ ] **`@State` and `@Binding` properly scoped** -- `@State` is owned by the view. `@Binding` is a reference to state owned elsewhere. Do not pass `@State` where `@Binding` is intended.
- [ ] **Environment values preferred over deep prop drilling** -- Use `@Environment` or custom `EnvironmentKey` instead of passing values through many view layers.
- [ ] **`PreferenceKey` for child-to-parent communication** -- When a child view needs to communicate data upward, use `PreferenceKey` rather than closures or bindings.
- [ ] **`ViewModifier` for reusable styling** -- Repeated modifier chains should be extracted into a custom `ViewModifier`.
- [ ] **Subviews extracted for readability** -- Large view bodies should be broken into named subviews or computed properties.

### iOS 17+ Patterns (when targeting iOS 17+)

- [ ] **`@Observable` used instead of `ObservableObject`** -- `@Observable` provides automatic, fine-grained tracking without `@Published` wrappers.
- [ ] **`@Bindable` used instead of `@ObservedObject`** -- When using `@Observable`, use `@Bindable` for two-way bindings.
- [ ] **`withObservationTracking` for fine-grained updates** -- Use observation tracking for non-SwiftUI contexts that need to react to property changes.
- [ ] **`@Environment(\.modelContext)` for SwiftData** -- Access the SwiftData model context through the environment, not through manual dependency injection.
- [ ] **New `onChange(of:initial:)` signature used** -- The iOS 17+ `onChange` takes an `initial` parameter and provides both old and new values.

## Accessibility Checks

- [ ] **`accessibilityLabel` provided for non-text elements** -- Images, icons, and custom controls must have descriptive labels for VoiceOver.
- [ ] **`accessibilityHint` provided for non-obvious actions** -- Interactive elements whose purpose is not clear from the label alone should include a hint.
- [ ] **Touch targets at least 44x44 points** -- Apple's Human Interface Guidelines require a minimum touch target size of 44x44 points.
- [ ] **Dynamic Type supported** -- Text should scale with the user's preferred content size. Use system fonts or scaled custom fonts.
- [ ] **Color contrast meets WCAG 4.5:1 ratio** -- Text and interactive elements must be distinguishable for users with low vision.
- [ ] **VoiceOver navigation order correct** -- The reading order should follow the visual layout logically. Use `accessibilitySortPriority` to adjust if needed.

## Localization Checks

- [ ] **No hardcoded user-facing strings** -- All strings displayed to the user must be localized using `String(localized:)`, `LocalizedStringKey`, or String Catalogs.
- [ ] **String Catalog entries present** -- Verify that new user-facing strings have corresponding entries in `.xcstrings` files.
- [ ] **Formatted strings use localized formatters** -- Dates, numbers, and currencies must use `DateFormatter`, `NumberFormatter`, or `FormatStyle` with locale awareness.
- [ ] **Right-to-left (RTL) layout tested** -- UI must render correctly for RTL languages (Arabic, Hebrew). Use `.flipsForRightToLeftLayoutDirection` and avoid hardcoded leading/trailing assumptions.
- [ ] **Pluralization handled** -- Strings with counts must use proper pluralization rules via String Catalogs or `Localizable.stringsdict`.

## Test Code Quality Checks

- [ ] **Tests follow Arrange-Act-Assert pattern** -- Each test should clearly separate setup, action, and verification phases.
- [ ] **Mock objects properly isolated** -- Use protocol-based mocking. Mocks should implement protocols, not subclass concrete types.
- [ ] **Async tests use `async/await`** -- Prefer native async test methods over `XCTestExpectation` workarounds for cleaner async testing.
- [ ] **UI tests use Page Object pattern** -- UI test interactions should be abstracted into Page Objects for maintainability and reuse.
- [ ] **No flaky tests** -- Tests must not depend on timing, execution order, or external state. Use deterministic inputs and mock external dependencies.
- [ ] **Test names describe behavior** -- Test method names should describe the scenario and expected outcome, not the implementation (e.g., `test_login_withInvalidCredentials_showsError`).
- [ ] **Swift Testing considered for iOS 16+** -- For newer projects, consider using Swift Testing (`@Test`, `#expect`) for more expressive test definitions.

## UIKit Interop Checks (if applicable)

When SwiftUI views wrap UIKit components, verify lifecycle and memory management.

- [ ] **`UIViewRepresentable` cleanup in `dismantleUIView`** -- Release resources, remove observers, and invalidate timers in `dismantleUIView(_:coordinator:)`.
- [ ] **`Coordinator` memory management** -- The coordinator must not create retain cycles with the UIView or the SwiftUI context. Use `weak` references where appropriate.
- [ ] **`makeUIView` vs `updateUIView` responsibilities clear** -- `makeUIView` creates and configures the view once. `updateUIView` updates it when SwiftUI state changes. Do not re-create the view in `updateUIView`.
- [ ] **`UIViewControllerRepresentable` lifecycle handled** -- Ensure `makeUIViewController` and `updateUIViewController` correctly manage the controller's lifecycle, especially for navigation and presentation.
