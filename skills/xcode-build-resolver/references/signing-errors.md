# Signing, Linking & Build Infrastructure Errors

Code signing issues, linker errors, architecture mismatches, dependency resolution, and CI/CD build failures.

## Code Signing Errors

### Certificate Issues

**Error:** `No signing certificate "iOS Distribution" found`

```bash
# Check available certificates
security find-identity -v -p codesigning

# Download certificates from Apple Developer Portal
# Xcode > Preferences > Accounts > Download Manual Profiles

# Enable automatic signing
# Xcode > Target > Signing & Capabilities > Automatically manage signing
```

### Provisioning Profile Issues

**Error:** `Provisioning profile doesn't include signing certificate`

```bash
# FIX 1: Regenerate profile in Developer Portal
# Include the correct certificate

# FIX 2: Let Xcode manage profiles
# Automatically manage signing = YES

# FIX 3: Clear old profiles and re-download
rm -rf ~/Library/MobileDevice/Provisioning\ Profiles/*
# Then re-download in Xcode
```

**Common signing checklist:**
1. Certificate is valid and not expired (`security find-identity -v -p codesigning`)
2. Provisioning profile matches the bundle identifier
3. Provisioning profile includes the signing certificate
4. Team is selected in Xcode project settings
5. For distribution: using Distribution certificate, not Development

## Linker Errors

### Missing Framework

**Error:** `ld: framework not found SomeFramework`

```bash
# FIX 1: Add to Link Binary With Libraries
# Target > Build Phases > Link Binary With Libraries > + > Add framework

# FIX 2: Check Framework Search Paths
# Build Settings > Framework Search Paths

# FIX 3: For SPM packages, clean and resolve
swift package clean
swift package resolve
```

### Duplicate Symbols

**Error:** `ld: duplicate symbol '_someFunction' in:`

```bash
# FIX 1: Find duplicate definitions
grep -r "func someFunction" --include="*.swift"

# FIX 2: Check for conflicting libraries
# Remove duplicate dependency from Podfile/Package.swift

# FIX 3: Use -ObjC linker flag carefully
# Build Settings > Other Linker Flags
```

**Common causes of duplicate symbols:**
- Same file added to multiple targets
- Two libraries that both include the same dependency
- Objective-C categories loaded with `-ObjC` flag from multiple sources
- Static library linked in both app and framework target

## Architecture Mismatch

**Error:** `building for iOS Simulator, but linking in object file built for iOS`

```bash
# FIX 1: Clean build folder
rm -rf ~/Library/Developer/Xcode/DerivedData

# FIX 2: Check EXCLUDED_ARCHS
# Build Settings > Excluded Architectures
# For Simulator: arm64 (on Intel Mac) or x86_64 (on Apple Silicon)

# FIX 3: Build for correct destination
xcodebuild -scheme MyApp \
  -destination 'platform=iOS Simulator,name=iPhone 15,OS=17.0' build
```

**Architecture quick reference:**

| Target | Apple Silicon Mac | Intel Mac |
|--------|-------------------|-----------|
| iOS Device | `arm64` | `arm64` |
| iOS Simulator | `arm64` | `x86_64` |
| macOS | `arm64` | `x86_64` |
| Mac Catalyst | `arm64` | `x86_64` |

## SPM / CocoaPods Resolution

### SPM Issues

**Error:** `package resolution failed`

```bash
# FIX 1: Reset package caches
rm -rf ~/Library/Caches/org.swift.swiftpm
rm -rf .build

# FIX 2: Resolve dependencies
swift package resolve

# FIX 3: Update to latest compatible versions
swift package update

# FIX 4: In Xcode
# File > Packages > Reset Package Caches
# File > Packages > Resolve Package Versions
```

**SPM troubleshooting checklist:**
1. Is the repository URL correct and accessible?
2. Does the version range in `Package.swift` include any available tags?
3. Are there circular dependencies?
4. Is the network available (check proxy/VPN settings)?
5. Try deleting `Package.resolved` and re-resolving

### CocoaPods Issues

**Error:** `Unable to find a specification for 'SomePod'`

```bash
# FIX 1: Update repo
pod repo update

# FIX 2: Install with repo update
pod install --repo-update

# FIX 3: Clear cache and reinstall
pod cache clean --all
rm -rf Pods Podfile.lock
pod install
```

**CocoaPods troubleshooting checklist:**
1. Is the pod name spelled correctly?
2. Is the version constraint satisfiable?
3. Is the source repo up to date (`pod repo update`)?
4. Are you opening `.xcworkspace` (not `.xcodeproj`)?
5. For private pods: is the private spec repo added?

## CI/CD Build Errors

### Xcode Cloud Errors

**Error:** `Could not resolve package dependencies` (private SPM repos)

```bash
# FIX 1: Add SSH key for private repos
# App Store Connect > Xcode Cloud > Settings > Source Code Access

# FIX 2: Use HTTPS with access token in Package.swift
.package(url: "https://x-access-token:$(GIT_TOKEN)@github.com/org/repo.git", from: "1.0.0")

# FIX 3: Move to public repo or include source directly
```

### GitHub Actions Errors

**Error:** `xcode-select: error: tool 'xcodebuild' requires Xcode`

```yaml
# FIX: Add Xcode setup step to workflow
- uses: maxim-lobanov/setup-xcode@v1
  with:
    xcode-version: '15.4'
```

**Error:** `No signing certificate "iOS Distribution" found` (CI has no certificates)

```yaml
# FIX: Import certificates securely in workflow
- name: Install Certificates
  env:
    P12_PASSWORD: ${{ secrets.P12_PASSWORD }}
    P12_BASE64: ${{ secrets.P12_BASE64 }}
    KEYCHAIN_PASSWORD: ${{ secrets.KEYCHAIN_PASSWORD }}
  run: |
    CERTIFICATE_PATH=$RUNNER_TEMP/certificate.p12
    KEYCHAIN_PATH=$RUNNER_TEMP/app-signing.keychain-db

    # Decode certificate
    echo -n "$P12_BASE64" | base64 --decode -o $CERTIFICATE_PATH

    # Create and configure keychain
    security create-keychain -p "$KEYCHAIN_PASSWORD" $KEYCHAIN_PATH
    security set-keychain-settings -lut 21600 $KEYCHAIN_PATH
    security unlock-keychain -p "$KEYCHAIN_PASSWORD" $KEYCHAIN_PATH

    # Import certificate
    security import $CERTIFICATE_PATH -P "$P12_PASSWORD" -A -t cert -f pkcs12 -k $KEYCHAIN_PATH
    security set-key-partition-list -S apple-tool:,apple: -k "$KEYCHAIN_PASSWORD" $KEYCHAIN_PATH

    # Add to search list
    security list-keychain -d user -s $KEYCHAIN_PATH

    # Cleanup
    rm -f $CERTIFICATE_PATH

- name: Cleanup Keychain
  if: always()
  run: |
    security delete-keychain $RUNNER_TEMP/app-signing.keychain-db || true
```

### Fastlane Errors

**Error:** `Could not find 'gym'`

```bash
# FIX: Install via Bundler (recommended)
bundle install
bundle exec fastlane build
```

**Error:** `Code signing is required for product type 'Application'`

```ruby
# FIX: Use match for code signing
lane :build do
  match(type: "appstore", readonly: true)
  gym(scheme: "MyApp")
end
```

## Quick Reference Commands

### Build Commands

```bash
# Debug build (xcodeproj)
xcodebuild -scheme MyApp -configuration Debug build

# Debug build (workspace -- required for CocoaPods)
xcodebuild -workspace MyApp.xcworkspace -scheme MyApp -configuration Debug build

# Release build
xcodebuild -scheme MyApp -configuration Release build

# Build for simulator
xcodebuild -scheme MyApp -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 15' build

# Build for device
xcodebuild -scheme MyApp -sdk iphoneos \
  -destination 'generic/platform=iOS' build

# Archive
xcodebuild -workspace MyApp.xcworkspace -scheme MyApp \
  -archivePath MyApp.xcarchive archive

# Build with specific Xcode version
DEVELOPER_DIR=/Applications/Xcode-15.4.app xcodebuild -scheme MyApp build
```

### Clean Commands

```bash
# Clean build folder
xcodebuild clean -scheme MyApp

# Clear derived data
rm -rf ~/Library/Developer/Xcode/DerivedData

# Clear SPM cache
rm -rf ~/Library/Caches/org.swift.swiftpm

# Clear CocoaPods cache
pod cache clean --all
```

### Dependency Commands

```bash
# SPM resolve
swift package resolve

# SPM update
swift package update

# CocoaPods install
pod install --repo-update
```

### Diagnostic Commands

```bash
# Show build settings
xcodebuild -scheme MyApp -showBuildSettings

# List schemes
xcodebuild -list

# Check code signing identities
security find-identity -v -p codesigning

# SwiftLint
swiftlint lint --strict

# Quick single-file type check
swiftc -typecheck -sdk $(xcrun --show-sdk-path --sdk iphonesimulator) path/to/File.swift
```

## Build Error Report Format

```markdown
# Build Error Resolution Report

**Build Target:** Debug / Release / Archive
**Scheme:** MyApp
**Initial Errors:** X
**Errors Fixed:** Y
**Build Status:** PASSING / FAILING

## Errors Fixed

### 1. [Error Category - e.g., Swift Compilation]
**Location:** `Sources/Features/Home/HomeView.swift:45`
**Error Message:**
Value of optional type 'String?' must be unwrapped to a value of type 'String'

**Root Cause:** Missing optional unwrapping

**Fix Applied:**
- let title = user.name
+ let title = user.name ?? "Unknown"

**Lines Changed:** 1
**Impact:** NONE - Type safety fix only

## Verification Steps

1. Debug build passes: xcodebuild -scheme MyApp -configuration Debug build
2. Release build succeeds: xcodebuild -scheme MyApp -configuration Release build
3. SwiftLint check passes: swiftlint lint
4. No new errors introduced
5. Simulator run works
6. Tests still passing: xcodebuild test -scheme MyApp

## Summary

- Total errors resolved: X
- Total lines changed: Y
- Build status: PASSING
- Blocking issues: 0 remaining

## Next Steps

- [ ] Run full test suite
- [ ] Test on physical device
- [ ] Archive for TestFlight (if release)
```
