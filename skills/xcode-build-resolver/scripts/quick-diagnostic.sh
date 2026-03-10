#!/usr/bin/env bash
#
# quick-diagnostic.sh
# Quick Xcode/Swift build diagnostic tool.
#
# Usage:
#   ./quick-diagnostic.sh path/to/File.swift          # Single file type-check
#   ./quick-diagnostic.sh path/to/*.swift              # Multiple files type-check
#   ./quick-diagnostic.sh --scheme MyApp               # Full xcodebuild
#   ./quick-diagnostic.sh --scheme MyApp --workspace MyApp.xcworkspace
#
# Runs swiftc -typecheck for single file diagnostics.
# Falls back to xcodebuild for full build.
# Reports error count and categories.

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# ── Helpers ──────────────────────────────────────────────────────────

usage() {
    cat <<EOF
Usage:
  $(basename "$0") <file.swift> [file2.swift ...]   Single/multi file type-check
  $(basename "$0") --scheme <SchemeName>            Full xcodebuild
  $(basename "$0") --scheme <Name> --workspace <Name.xcworkspace>

Options:
  --scheme <name>       Xcode scheme name (triggers full build)
  --workspace <path>    Xcode workspace path (for CocoaPods projects)
  --configuration <cfg> Build configuration (default: Debug)
  --sdk <sdk>           SDK to use (default: iphonesimulator)
  -h, --help            Show this help message
EOF
    exit 0
}

count_errors() {
    local output="$1"
    local total compilation linker signing import_mod other

    total=$(echo "$output" | grep -c " error:" 2>/dev/null || echo 0)
    compilation=$(echo "$output" | grep -c "error:.*cannot\|error:.*type\|error:.*expected\|error:.*value of\|error:.*missing\|error:.*no member\|error:.*undeclared\|error:.*protocol" 2>/dev/null || echo 0)
    linker=$(echo "$output" | grep -c "ld: \|linker\|Undefined symbols\|duplicate symbol" 2>/dev/null || echo 0)
    signing=$(echo "$output" | grep -c "signing\|codesign\|provisioning\|certificate" 2>/dev/null || echo 0)
    import_mod=$(echo "$output" | grep -c "No such module\|error:.*import\|could not find module" 2>/dev/null || echo 0)
    other=$((total - compilation - linker - signing - import_mod))
    if [ "$other" -lt 0 ]; then
        other=0
    fi

    echo ""
    echo -e "${CYAN}═══════════════════════════════════════${NC}"
    echo -e "${CYAN}  Build Diagnostic Summary${NC}"
    echo -e "${CYAN}═══════════════════════════════════════${NC}"

    if [ "$total" -eq 0 ]; then
        echo -e "  ${GREEN}No errors found${NC}"
    else
        echo -e "  ${RED}Total errors:        ${total}${NC}"
        echo ""
        [ "$compilation" -gt 0 ] && echo -e "  ${YELLOW}Compilation errors:  ${compilation}${NC}"
        [ "$import_mod" -gt 0 ]  && echo -e "  ${YELLOW}Import/Module errors: ${import_mod}${NC}"
        [ "$linker" -gt 0 ]      && echo -e "  ${YELLOW}Linker errors:       ${linker}${NC}"
        [ "$signing" -gt 0 ]     && echo -e "  ${YELLOW}Signing errors:      ${signing}${NC}"
        [ "$other" -gt 0 ]       && echo -e "  ${YELLOW}Other errors:        ${other}${NC}"
    fi

    echo -e "${CYAN}═══════════════════════════════════════${NC}"
    echo ""

    return "$total"
}

# ── Parse Arguments ──────────────────────────────────────────────────

SCHEME=""
WORKSPACE=""
CONFIGURATION="Debug"
SDK="iphonesimulator"
FILES=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            ;;
        --scheme)
            SCHEME="$2"
            shift 2
            ;;
        --workspace)
            WORKSPACE="$2"
            shift 2
            ;;
        --configuration)
            CONFIGURATION="$2"
            shift 2
            ;;
        --sdk)
            SDK="$2"
            shift 2
            ;;
        *)
            FILES+=("$1")
            shift
            ;;
    esac
done

# ── Validate Input ───────────────────────────────────────────────────

if [ -z "$SCHEME" ] && [ ${#FILES[@]} -eq 0 ]; then
    echo -e "${RED}Error: Provide Swift file path(s) or --scheme <name>${NC}"
    echo ""
    usage
fi

# ── Run Diagnostics ──────────────────────────────────────────────────

if [ ${#FILES[@]} -gt 0 ]; then
    # --- Quick Diagnostics: swiftc -typecheck ---
    echo -e "${CYAN}Running quick diagnostics (swiftc -typecheck)...${NC}"
    echo -e "  Files: ${FILES[*]}"
    echo ""

    SDK_PATH=$(xcrun --show-sdk-path --sdk "$SDK" 2>/dev/null || echo "")
    if [ -z "$SDK_PATH" ]; then
        echo -e "${RED}Error: Could not find SDK path for '${SDK}'${NC}"
        echo "  Make sure Xcode is installed and xcode-select is configured."
        exit 1
    fi

    BUILD_OUTPUT=$(swiftc -typecheck -sdk "$SDK_PATH" "${FILES[@]}" 2>&1 || true)

    if [ -n "$BUILD_OUTPUT" ]; then
        echo "$BUILD_OUTPUT"
    fi

    count_errors "$BUILD_OUTPUT"
    ERROR_COUNT=$?

    if [ "$ERROR_COUNT" -eq 0 ]; then
        echo -e "${GREEN}Quick diagnostics passed. No errors detected.${NC}"
        exit 0
    else
        echo -e "${YELLOW}Tip: Fix the errors above, then re-run this script to verify.${NC}"
        echo -e "${YELLOW}If errors persist, try a full build: $0 --scheme <YourScheme>${NC}"
        exit 1
    fi

else
    # --- Full Build: xcodebuild ---
    echo -e "${CYAN}Running full build (xcodebuild)...${NC}"
    echo -e "  Scheme:        ${SCHEME}"
    echo -e "  Configuration: ${CONFIGURATION}"
    [ -n "$WORKSPACE" ] && echo -e "  Workspace:     ${WORKSPACE}"
    echo ""

    BUILD_CMD="xcodebuild"
    [ -n "$WORKSPACE" ] && BUILD_CMD="$BUILD_CMD -workspace $WORKSPACE"
    BUILD_CMD="$BUILD_CMD -scheme $SCHEME -configuration $CONFIGURATION build"

    BUILD_OUTPUT=$(eval "$BUILD_CMD" 2>&1 || true)

    # Show only error lines to keep output manageable
    ERROR_LINES=$(echo "$BUILD_OUTPUT" | grep " error:" || true)
    WARNING_LINES=$(echo "$BUILD_OUTPUT" | grep " warning:" || true)

    WARNING_COUNT=$(echo "$BUILD_OUTPUT" | grep -c " warning:" 2>/dev/null || echo 0)

    if [ -n "$ERROR_LINES" ]; then
        echo -e "${RED}Errors:${NC}"
        echo "$ERROR_LINES"
        echo ""
    fi

    if [ -n "$WARNING_LINES" ]; then
        echo -e "${YELLOW}Warnings (${WARNING_COUNT}):${NC}"
        echo "$WARNING_LINES" | head -20
        if [ "$WARNING_COUNT" -gt 20 ]; then
            echo "  ... and $((WARNING_COUNT - 20)) more warnings"
        fi
        echo ""
    fi

    count_errors "$BUILD_OUTPUT"
    ERROR_COUNT=$?

    if [ "$ERROR_COUNT" -eq 0 ]; then
        echo -e "${GREEN}Build succeeded with ${WARNING_COUNT} warning(s).${NC}"
        exit 0
    else
        echo -e "${RED}Build failed. Fix the errors listed above.${NC}"
        echo -e "${YELLOW}Tip: For individual file checks, run:${NC}"
        echo -e "${YELLOW}  $0 path/to/ErrorFile.swift${NC}"
        exit 1
    fi
fi
