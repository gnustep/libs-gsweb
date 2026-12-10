#!/bin/sh

# GSWTaskD Test Script
# Tests various endpoints and functionality of the GSWTaskD daemon

# Configuration
GSWTASKD_HOST="${GSWTASKD_HOST:-localhost}"
GSWTASKD_PORT="${GSWTASKD_PORT:-1085}"
GSWTASKD_BASE_URL="http://${GSWTASKD_HOST}:${GSWTASKD_PORT}"

# Colors for output (if supported)
if [ -t 1 ]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    NC='\033[0m' # No Color
else
    RED=''
    GREEN=''
    YELLOW=''
    NC=''
fi

# Test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

# Helper function to print test results
print_test() {
    test_name="$1"
    status="$2"
    message="$3"
    
    TESTS_RUN=$((TESTS_RUN + 1))
    
    if [ "$status" = "PASS" ]; then
        echo -e "${GREEN}✓${NC} $test_name"
        if [ -n "$message" ]; then
            echo -e "  $message"
        fi
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}✗${NC} $test_name"
        if [ -n "$message" ]; then
            echo -e "  $message"
        fi
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# Helper function to make HTTP request
make_request() {
    method="$1"
    endpoint="$2"
    
    cmd="curl -s -w '\n%{http_code}' -X $method"
    
    if [ -n "$data" ]; then
        cmd="$cmd -H 'Content-Type: application/json' -d '$data'"
    fi
    
    cmd="$cmd '$GSWTASKD_BASE_URL$endpoint'"
    
    eval $cmd
}

# Test WOMP protocol endpoints
test_womp_lifebeat() {
    response=$(make_request "GET" "/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=lifebeat")
    
    if echo "$response" | grep -q "GSWTaskD: Lifebeat received"; then
        print_test "WOMP lifebeat endpoint" "PASS" "Found 'GSWTaskD: Lifebeat received' in response"
    else
        print_test "WOMP lifebeat endpoint" "FAIL" "Expected 'GSWTaskD: Lifebeat received' in response"
    fi
}

# Test WOMP hasStarted endpoint
test_womp_has_started() {
    response=$(make_request "GET" "/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=hasStarted")
    
    if echo "$response" | grep -q "GSWTaskD: Instance started"; then
        print_test "WOMP hasStarted endpoint" "PASS" "Found 'GSWTaskD: Instance started' in response"
    else
        print_test "WOMP hasStarted endpoint" "FAIL" "Expected 'GSWTaskD: Instance started' in response"
    fi
}

# Test WOMP willStop endpoint
test_womp_will_stop() {
    response=$(make_request "GET" "/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=willStop")
    
    if echo "$response" | grep -q "GSWTaskD: Instance will stop"; then
        print_test "WOMP willStop endpoint" "PASS" "Found 'GSWTaskD: Instance will stop' in response"
    else
        print_test "WOMP willStop endpoint" "FAIL" "Expected 'GSWTaskD: Instance will stop' in response"
    fi
}

# Test WOMP willCrash endpoint
test_womp_will_crash() {
    response=$(make_request "GET" "/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=willCrash")
    
    if echo "$response" | grep -q "GSWTaskD: Instance will crash"; then
        print_test "WOMP willCrash endpoint" "PASS" "Found 'GSWTaskD: Instance will crash' in response"
    else
        print_test "WOMP willCrash endpoint" "FAIL" "Expected 'GSWTaskD: Instance will crash' in response"
    fi
}

# Test timeout behavior
test_timeout() {
    echo "Testing timeout behavior (5 seconds)..."
    if command -v timeout >/dev/null 2>&1; then
        timeout 5 curl -s http://$GSWTASKD_HOST:$GSWTASKD_PORT/nonexistent > /dev/null
        if [ $? -eq 124 ]; then
            print_test "Timeout handling" "PASS" "Timeout implemented correctly"
        else
            print_test "Timeout handling" "FAIL" "Timeout not working properly"
        fi
    else
        print_test "Timeout handling" "FAIL" "timeout command not available"
    fi
}

# Test malformed request
test_malformed() {
    response=$(make_request "GET" "/invalid/path/that/does/not/exist")
    http_code=$?
    
    if [ $http_code -eq 404 ] || [ $http_code -eq 400 ]; then
        print_test "Malformed request" "PASS" "Error handling working"
    else
        print_test "Malformed request" "FAIL" "Incorrect error code"
    fi
}

# Test the new multi-argument testing method
test_multi_arg() {
    response=$(make_request "GET" "/test/multi/arg1/arg2/arg3")
    
    if echo "$response" | grep -q "arg1" && echo "$response" | grep -q "arg2" && echo "$response" | grep -q "arg3"; then
        print_test "Multiple arguments" "PASS" "All expected arguments found"
    else
        print_test "Multiple arguments" "FAIL" "Expected arguments not found in response"
    fi
}

# Main test execution
run_all_tests() {
    echo "GSWTaskD WOMP Protocol Test Suite"
    echo "=============================="
    echo ""

    # Test server health first
    echo "Testing server health..."
    if make_request "GET" "/" | grep -q "."; then
        print_test "Server health check" "PASS" "Server is responding"
    else
        print_test "Server health check" "FAIL" "Server is not responding"
    fi
    
    # Run all WOMP protocol tests
    test_womp_lifebeat
    test_womp_has_started
    test_womp_will_stop
    test_womp_will_crash
    test_malformed
    test_timeout
    test_multi_arg
    
    # Print summary
    echo ""
    echo "Tests run: $TESTS_RUN"
    echo "Passed: $TESTS_PASSED"
    echo "Failed: $TESTS_FAILED"
    
    if [ $TESTS_FAILED -eq 0 ]; then
        echo -e "${GREEN}All tests passed!${NC}"
        return 0
    else
        echo -e "${RED}Some tests failed.${NC}"
        return 1
    fi
}

# Run command line argument parsing
case "$1" in
    --lifebeat)
        test_womp_lifebeat
        ;;
    --hasStarted|--has-started)
        test_womp_has_started
        ;;
    --willStop|--will-stop)
        test_womp_will_stop
        ;;
    --willCrash|--will-crash)
        test_womp_will_crash
        ;;
    --timeout)
        test_timeout
        ;;
    --all)
        run_all_tests
        ;;
    *)
        echo "Usage: $0 [option]"
        echo "Options:"
        echo "  --lifebeat    Test WOMP lifebeat endpoint"
        echo "  --hasStarted  Test WOMP hasStarted endpoint"
        echo "  --willStop    Test WOMP willStop endpoint"
        echo "  --willCrash   Test WOMP willCrash endpoint"
        echo "  --timeout     Test timeout behavior"
        echo "  --all         Run all tests"
        echo "  (no option)   Run all tests"
        exit 1
        ;;
esac