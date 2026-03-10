#!/bin/bash
# run-tests.sh - Run iOS tests with coverage using xcodebuild
#
# Usage:
#   ./run-tests.sh <scheme> [options]
#
# Options:
#   --all              Run all tests (default)
#   --unit             Run unit tests only
#   --ui               Run UI tests only
#   --class <name>     Run a specific test class
#   --method <name>    Run a specific test method (requires --class)
#   --device <name>    Simulator device name (default: iPhone 16)
#   --os <version>     iOS version (default: latest)
#   --coverage         Enable code coverage (default: enabled)
#   --no-coverage      Disable code coverage
#   --result-bundle    Path for .xcresult bundle
#   --retry <count>    Retry failed tests N times
#   --parallel         Enable parallel testing
#   --quiet            Suppress verbose output
#   --help             Show this help message
#
# Examples:
#   ./run-tests.sh MyApp
#   ./run-tests.sh MyApp --unit
#   ./run-tests.sh MyApp --ui --device "iPhone SE (3rd generation)"
#   ./run-tests.sh MyApp --class LoginViewModelTests
#   ./run-tests.sh MyApp --class LoginViewModelTests --method testLoginSuccess
#   ./run-tests.sh MyApp --coverage --result-bundle ./TestResults.xcresult
#   ./run-tests.sh MyApp --retry 3 --parallel

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default values
SCHEME=""
DEVICE="iPhone 16"
OS_VERSION=""
TEST_TYPE="all"
TEST_CLASS=""
TEST_METHOD=""
COVERAGE="YES"
RESULT_BUNDLE=""
RETRY_COUNT=0
PARALLEL="NO"
QUIET="NO"

# ============================================================
# Functions
# ============================================================

print_usage() {
    echo "Usage: $0 <scheme> [options]"
    echo ""
    echo "Options:"
    echo "  --all              Run all tests (default)"
    echo "  --unit             Run unit tests only"
    echo "  --ui               Run UI tests only"
    echo "  --class <name>     Run a specific test class"
    echo "  --method <name>    Run a specific test method (requires --class)"
    echo "  --device <name>    Simulator device name (default: iPhone 16)"
    echo "  --os <version>     iOS version (default: latest)"
    echo "  --coverage         Enable code coverage (default: enabled)"
    echo "  --no-coverage      Disable code coverage"
    echo "  --result-bundle    Path for .xcresult bundle"
    echo "  --retry <count>    Retry failed tests N times"
    echo "  --parallel         Enable parallel testing"
    echo "  --quiet            Suppress verbose output"
    echo "  --help             Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 MyApp"
    echo "  $0 MyApp --unit"
    echo "  $0 MyApp --ui --device \"iPhone SE (3rd generation)\""
    echo "  $0 MyApp --class LoginViewModelTests"
    echo "  $0 MyApp --coverage --result-bundle ./TestResults.xcresult"
}

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[PASS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[FAIL]${NC} $1"
}

# ============================================================
# Parse Arguments
# ============================================================

if [ $# -lt 1 ]; then
    print_usage
    exit 1
fi

# First argument is always the scheme
SCHEME="$1"
shift

while [ $# -gt 0 ]; do
    case "$1" in
        --all)
            TEST_TYPE="all"
            ;;
        --unit)
            TEST_TYPE="unit"
            ;;
        --ui)
            TEST_TYPE="ui"
            ;;
        --class)
            shift
            TEST_CLASS="$1"
            ;;
        --method)
            shift
            TEST_METHOD="$1"
            ;;
        --device)
            shift
            DEVICE="$1"
            ;;
        --os)
            shift
            OS_VERSION="$1"
            ;;
        --coverage)
            COVERAGE="YES"
            ;;
        --no-coverage)
            COVERAGE="NO"
            ;;
        --result-bundle)
            shift
            RESULT_BUNDLE="$1"
            ;;
        --retry)
            shift
            RETRY_COUNT="$1"
            ;;
        --parallel)
            PARALLEL="YES"
            ;;
        --quiet)
            QUIET="YES"
            ;;
        --help)
            print_usage
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            print_usage
            exit 1
            ;;
    esac
    shift
done

# ============================================================
# Validate
# ============================================================

if [ -z "$SCHEME" ]; then
    log_error "Scheme name is required"
    print_usage
    exit 1
fi

if [ -n "$TEST_METHOD" ] && [ -z "$TEST_CLASS" ]; then
    log_error "--method requires --class to be specified"
    exit 1
fi

# ============================================================
# Build Destination
# ============================================================

DESTINATION="platform=iOS Simulator,name=${DEVICE}"
if [ -n "$OS_VERSION" ]; then
    DESTINATION="${DESTINATION},OS=${OS_VERSION}"
fi

# ============================================================
# Build xcodebuild Command
# ============================================================

CMD="xcodebuild test"
CMD="${CMD} -scheme \"${SCHEME}\""
CMD="${CMD} -destination '${DESTINATION}'"
CMD="${CMD} -enableCodeCoverage ${COVERAGE}"

# Test filtering
case "$TEST_TYPE" in
    unit)
        CMD="${CMD} -only-testing:${SCHEME}Tests"
        ;;
    ui)
        CMD="${CMD} -only-testing:${SCHEME}UITests"
        ;;
    all)
        # No filter - run all tests
        ;;
esac

# Specific test class
if [ -n "$TEST_CLASS" ]; then
    if [ "$TEST_TYPE" = "ui" ]; then
        TARGET="${SCHEME}UITests"
    else
        TARGET="${SCHEME}Tests"
    fi

    if [ -n "$TEST_METHOD" ]; then
        CMD="${CMD} -only-testing:${TARGET}/${TEST_CLASS}/${TEST_METHOD}"
    else
        CMD="${CMD} -only-testing:${TARGET}/${TEST_CLASS}"
    fi
fi

# Result bundle
if [ -n "$RESULT_BUNDLE" ]; then
    # Remove existing bundle to avoid conflicts
    if [ -d "$RESULT_BUNDLE" ]; then
        rm -rf "$RESULT_BUNDLE"
    fi
    CMD="${CMD} -resultBundlePath ${RESULT_BUNDLE}"
fi

# Retry
if [ "$RETRY_COUNT" -gt 0 ]; then
    CMD="${CMD} -retry-tests-on-failure"
    CMD="${CMD} -test-iterations $((RETRY_COUNT + 1))"
fi

# Parallel testing
if [ "$PARALLEL" = "YES" ]; then
    CMD="${CMD} -parallel-testing-enabled YES"
fi

# Disable code signing for CI
CMD="${CMD} CODE_SIGNING_ALLOWED=NO"

# ============================================================
# Run Tests
# ============================================================

log_info "Running tests for scheme: ${SCHEME}"
log_info "Device: ${DEVICE}"
log_info "Test type: ${TEST_TYPE}"
log_info "Coverage: ${COVERAGE}"

if [ -n "$TEST_CLASS" ]; then
    log_info "Test class: ${TEST_CLASS}"
fi
if [ -n "$TEST_METHOD" ]; then
    log_info "Test method: ${TEST_METHOD}"
fi

echo ""
log_info "Executing: ${CMD}"
echo ""

START_TIME=$(date +%s)

# Run and capture exit code
if [ "$QUIET" = "YES" ]; then
    eval "${CMD}" 2>&1 | tail -20
    TEST_EXIT_CODE=${PIPESTATUS[0]}
else
    eval "${CMD}" 2>&1
    TEST_EXIT_CODE=$?
fi

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))

echo ""

# ============================================================
# Results
# ============================================================

if [ $TEST_EXIT_CODE -eq 0 ]; then
    log_success "All tests passed (${DURATION}s)"
else
    log_error "Tests failed (${DURATION}s)"
fi

# ============================================================
# Coverage Report
# ============================================================

if [ "$COVERAGE" = "YES" ]; then
    echo ""
    log_info "Coverage Report:"

    if [ -n "$RESULT_BUNDLE" ] && [ -d "$RESULT_BUNDLE" ]; then
        xcrun xccov view --report "$RESULT_BUNDLE" 2>/dev/null || true
    else
        # Try to find the latest xcresult in derived data
        LATEST_RESULT=$(find ~/Library/Developer/Xcode/DerivedData -name "*.xcresult" -maxdepth 5 -type d 2>/dev/null | sort -r | head -1)
        if [ -n "$LATEST_RESULT" ]; then
            xcrun xccov view --report "$LATEST_RESULT" 2>/dev/null || true
        else
            log_warning "No .xcresult bundle found for coverage report"
            log_warning "Use --result-bundle <path> to specify output location"
        fi
    fi
fi

# ============================================================
# Summary
# ============================================================

echo ""
echo "============================================"
echo " Test Summary"
echo "============================================"
echo " Scheme:     ${SCHEME}"
echo " Device:     ${DEVICE}"
echo " Type:       ${TEST_TYPE}"
echo " Duration:   ${DURATION}s"
echo " Coverage:   ${COVERAGE}"
if [ -n "$RESULT_BUNDLE" ]; then
    echo " Bundle:     ${RESULT_BUNDLE}"
fi
if [ $TEST_EXIT_CODE -eq 0 ]; then
    echo -e " Result:     ${GREEN}PASSED${NC}"
else
    echo -e " Result:     ${RED}FAILED${NC}"
fi
echo "============================================"

exit $TEST_EXIT_CODE
