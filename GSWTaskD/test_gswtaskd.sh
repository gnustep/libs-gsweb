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

# Test REST API list endpoint
test_rest_list() {
    response=$(make_request "GET" "/list")
    
    if echo "$response" | grep -q "GSWTaskD Instance List"; then
        print_test "REST API list endpoint" "PASS" "Found 'GSWTaskD Instance List' in response"
    else
        print_test "REST API list endpoint" "FAIL" "Expected 'GSWTaskD Instance List' in response"
    fi
}

# Test REST API details endpoint
test_rest_details() {
    response=$(make_request "GET" "/details/DynamicElements/8080")
    
    if echo "$response" | grep -q "Details for DynamicElements"; then
        print_test "REST API details endpoint" "PASS" "Found 'Details for DynamicElements' in response"
    else
        print_test "REST API details endpoint" "FAIL" "Expected 'Details for DynamicElements' in response"
    fi
}

# Test REST API launch endpoint
test_rest_launch() {
    response=$(make_request "POST" "/launch/DynamicElements/8081")
    
    if echo "$response" | grep -q "GSWTaskD: Started DynamicElements on port 8081"; then
        print_test "REST API launch endpoint" "PASS" "Launch command accepted"
    else
        print_test "REST API launch endpoint" "FAIL" "Launch command was not accepted"
    fi
}

# Test REST API terminate endpoint
test_rest_terminate() {
    response=$(make_request "POST" "/terminate/DynamicElements/8080")
    
    if echo "$response" | grep -q "GSWTaskD: Terminated DynamicElements on port 8080"; then
        print_test "REST API terminate endpoint" "PASS" "Terminate command accepted"
    else
        print_test "REST API terminate endpoint" "FAIL" "Terminate command was not accepted"
    fi
}

# Test REST API restart endpoint
test_rest_restart() {
    response=$(make_request "POST" "/restart/DynamicElements/8080")
    
    if echo "$response" | grep -q "GSWTaskD: Restarted DynamicElements on port 8080"; then
        print_test "REST API restart endpoint" "PASS" "Restart command accepted"
    else
        print_test "REST API restart endpoint" "FAIL" "Restart command was not accepted"
    fi
}

# Test REST API kill endpoint
test_rest_kill() {
    response=$(make_request "POST" "/kill/DynamicElements/8080")
    
    if echo "$response" | grep -q "GSWTaskD: Killed DynamicElements on port 8080"; then
        print_test "REST API kill endpoint" "PASS" "Kill command accepted"
    else
        print_test "REST API kill endpoint" "FAIL" "Kill command was not accepted"
    fi
}

# Test statistics polling
test_statistics_polling() {
    echo "Testing statistics polling..."
    
    # Wait a moment for any statistics to be collected
    sleep 2
    
    # Try to get statistics from the REST API
    response=$(make_request "GET" "/statistics")
    
    if echo "$response" | grep -q "ActiveSessions\|WorkerCount\|TotalTransactions"; then
        print_test "Statistics collection" "PASS" "Statistics endpoint available"
    else
        print_test "Statistics collection" "FAIL" "Statistics not available"
    fi
}

# Test log file output
test_log_output() {
    echo "Testing log file output..."
    
    # Check if log directory exists
    log_dir="$HOME/Library/Logs/GSWTaskD"
    
    if [ -d "$log_dir" ]; then
        print_test "Log directory" "PASS" "Log directory exists at $log_dir"
    else
        print_test "Log directory" "FAIL" "Log directory does not exist at $log_dir"
    fi
}

# Test instance lifecycle
test_instance_lifecycle() {
    echo "Testing instance lifecycle..."
    
    # Start an instance
    response=$(make_request "POST" "/launch/DynamicElements/8082")
    
    if echo "$response" | grep -q "Started\|started"; then
        print_test "Instance launch" "PASS" "Instance launched successfully"
    else
        print_test "Instance launch" "FAIL" "Instance launch failed"
    fi
    
    # Check if instance is in list
    response=$(make_request "GET" "/list")
    
    if echo "$response" | grep -q "DynamicElements"; then
        print_test "Instance listing" "PASS" "Instance appears in list"
    else
        print_test "Instance listing" "FAIL" "Instance not found in list"
    fi
    
    # Terminate the instance
    response=$(make_request "POST" "/terminate/DynamicElements/8082")
    
    if echo "$response" | grep -q "Terminated\|terminated"; then
        print_test "Instance termination" "PASS" "Instance terminated successfully"
    else
        print_test "Instance termination" "FAIL" "Instance termination failed"
    fi
    
    # Check if instance is removed from list
    response=$(make_request "GET" "/list")
    
    if ! echo "$response" | grep -q "DynamicElements.*8082"; then
        print_test "Instance removal" "PASS" "Instance removed from list"
    else
        print_test "Instance removal" "FAIL" "Instance still appears in list"
    fi
}

# Test security - request size limit
test_security_request_size() {
    echo "Testing security - request size limit..."
    
    # Try to send a large request (over 1MB)
    # Use shell built-in to generate large string
    large_data=$(printf 'x%.0s' $(seq 1 1100000))
    
    # This should fail or be rejected
    response=$(make_request "POST" "/launch/DynamicElements/8080" "$large_data")
    
    # Check if the request was rejected or handled
    if echo "$response" | grep -q "413\|Entity Too Large\|error\|Error"; then
        print_test "Request size limit" "PASS" "Large request was rejected/handled properly"
    else
        print_test "Request size limit" "FAIL" "Large request was not properly handled"
    fi
}

# Test security - timeout behavior
test_security_timeout() {
    echo "Testing security - timeout behavior..."
    
    # Try to make a slow request that will timeout
    if command -v timeout >/dev/null 2>&1; then
        timeout 2 curl -s http://$GSWTASKD_HOST:$GSWTASKD_PORT/nonexistent > /dev/null 2>&1
        if [ $? -eq 124 ]; then
            print_test "Timeout handling" "PASS" "Timeout implemented correctly"
        else
            print_test "Timeout handling" "FAIL" "Timeout not working properly"
        fi
    else
        print_test "Timeout handling" "FAIL" "timeout command not available"
    fi
}

# Main test execution
run_all_tests() {
    echo "GSWTaskD Test Suite"
    echo "=================="
    echo ""

    # Test server health first
    echo "Testing server health..."
    if make_request "GET" "/" | grep -q "."; then
        print_test "Server health check" "PASS" "Server is responding"
    else
        print_test "Server health check" "FAIL" "Server is not responding"
    fi
    
    # Run all WOMP protocol tests
    echo ""
    echo "Testing WOMP protocol..."
    test_womp_lifebeat
    test_womp_has_started
    test_womp_will_stop
    test_womp_will_crash
    
    # Run REST API tests
    echo ""
    echo "Testing REST API..."
    test_rest_list
    test_rest_details
    test_rest_launch
    test_rest_terminate
    test_rest_restart
    test_rest_kill
    
    # Run other test categories
    echo ""
    echo "Testing additional functionality..."
    test_malformed
    test_timeout
    test_multi_arg
    
    # Run security tests
    echo ""
    echo "Testing security features..."
    test_security_request_size
    test_security_timeout
    
    # Run performance tests
    echo ""
    echo "Testing performance features..."
    test_statistics_polling
    test_instance_lifecycle
    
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
    --list)
        test_rest_list
        ;;
    --details)
        test_rest_details
        ;;
    --launch)
        test_rest_launch
        ;;
    --terminate)
        test_rest_terminate
        ;;
    --restart)
        test_rest_restart
        ;;
    --kill)
        test_rest_kill
        ;;
    --timeout)
        test_timeout
        ;;
    --security)
        test_security_request_size
        test_security_timeout
        ;;
    --performance)
        test_statistics_polling
        test_instance_lifecycle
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
        echo "  --list        Test REST API list endpoint"
        echo "  --details     Test REST API details endpoint"
        echo "  --launch      Test REST API launch endpoint"
        echo "  --terminate   Test REST API terminate endpoint"
        echo "  --restart     Test REST API restart endpoint"
        echo "  --kill        Test REST API kill endpoint"
        echo "  --timeout     Test timeout behavior"
        echo "  --security    Test security features"
        echo "  --performance Test performance features"
        echo "  --all         Run all tests"
        echo "  (no option)   Run all tests"
        exit 1
        ;;
esac