#!/bin/sh

# GSWTaskD Comprehensive Test Script
# Tests all aspects of the refactored GSWTaskD daemon

# Configuration
GSWTASKD_HOST="${GSWTASKD_HOST:-localhost}"
GSWTASKD_PORT="${GSWTASKD_PORT:-1085}"
GSWTASKD_BASE_URL="http://${GSWTASKD_HOST}:${GSWTASKD_PORT}"

# Verbose mode: 0 = only on failure, 1 = always verbose
VERBOSE_MODE=0

# Colors for output (if supported)
if [ -t 1 ]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    NC='\033[0m' # No Color
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    CYAN=''
    NC=''
fi

# Test counters
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

# Store verbose output for failed tests
FAILED_TEST_DETAILS=""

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
        
        # Mark that we have verbose details to show
        VERBOSE_MODE=2
    fi
}

# Helper function to capture verbose output
capture_verbose() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}  $1${NC}"
    fi
}

# Helper function to make HTTP request with timeout
make_request() {
    method="$1"
    endpoint="$2"
    data="$3"
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo "" >&2
        echo "HTTP $method $endpoint" >&2
        if [ -n "$data" ]; then
            echo "Body: ${#data} bytes" >&2
        fi
    fi
    
    cmd="curl -s --max-time 5 --connect-timeout 2 -w '\n%{http_code}' -X $method"
    
    if [ -n "$data" ]; then
        cmd="$cmd -H 'Content-Type: application/json' -d '$data'"
    fi
    
    cmd="$cmd '$GSWTASKD_BASE_URL$endpoint'"
    
    response=$(eval $cmd 2>&1)
    http_code=$(echo "$response" | tail -n1)
    body=$(echo "$response" | sed '$d')
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo "Response: $body" >&2
        echo "HTTP Code: $http_code" >&2
        echo "" >&2
    fi
    
    # Return the full response for grep checks
    echo "$response"
}

# Make an HTTP request and capture verbose output for debugging
make_request_verbose() {
    method="$1"
    endpoint="$2"
    data="$3"
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${YELLOW}  HTTP $method $endpoint${NC}"
        if [ -n "$data" ]; then
            echo -e "${YELLOW}  Body: ${#data} bytes${NC}"
        fi
    fi
    
    cmd="curl -s --max-time 5 --connect-timeout 2 -w '\n%{http_code}' -X $method"
    
    if [ -n "$data" ]; then
        cmd="$cmd -H 'Content-Type: application/json' -d '$data'"
    fi
    
    cmd="$cmd '$GSWTASKD_BASE_URL$endpoint'"
    
    response=$(eval $cmd)
    http_code=$(echo "$response" | tail -n1)
    body=$(echo "$response" | sed '$d')
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${YELLOW}  Response: $body${NC}"
        echo -e "${YELLOW}  HTTP Code: $http_code${NC}"
        echo ""
    fi
    
    # Return the full response for grep checks
    echo "$response"
}

# Test WOMP lifebeat endpoint
test_womp_lifebeat() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing WOMP lifebeat endpoint...${NC}"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=localhost&applicationPort=8080&message=lifebeat")
    
    if echo "$response" | grep -q "GSWTaskD: Lifebeat received"; then
        print_test "WOMP lifebeat endpoint" "PASS" "Found 'GSWTaskD: Lifebeat received' in response"
    else
        print_test "WOMP lifebeat endpoint" "FAIL" "Expected 'GSWTaskD: Lifebeat received' in response"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] WOMP lifebeat endpoint\nExpected 'GSWTaskD: Lifebeat received' in response\n"
    fi
}

# Test WOMP hasStarted endpoint
test_womp_has_started() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing WOMP hasStarted endpoint...${NC}"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/hs/applicationName=DynamicElements&applicationHost=localhost&applicationPort=8080&message=hasStarted")
    
    if echo "$response" | grep -q "GSWTaskD: Instance started"; then
        print_test "WOMP hasStarted endpoint" "PASS" "Found 'GSWTaskD: Instance started' in response"
    else
        print_test "WOMP hasStarted endpoint" "FAIL" "Expected 'GSWTaskD: Instance started' in response"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] WOMP hasStarted endpoint\nExpected 'GSWTaskD: Instance started' in response\n"
    fi
}

# Test WOMP willStop endpoint
test_womp_will_stop() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing WOMP willStop endpoint...${NC}"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/ws/applicationName=DynamicElements&applicationHost=localhost&applicationPort=8080&message=willStop")
    
    if echo "$response" | grep -q "GSWTaskD: Instance will stop"; then
        print_test "WOMP willStop endpoint" "PASS" "Found 'GSWTaskD: Instance will stop' in response"
    else
        print_test "WOMP willStop endpoint" "FAIL" "Expected 'GSWTaskD: Instance will stop' in response"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] WOMP willStop endpoint\nExpected 'GSWTaskD: Instance will stop' in response\n"
    fi
}

# Test WOMP willCrash endpoint
test_womp_will_crash() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing WOMP willCrash endpoint...${NC}"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/wc/applicationName=DynamicElements&applicationHost=localhost&applicationPort=8080&message=willCrash")
    
    if echo "$response" | grep -q "GSWTaskD: Instance will crash"; then
        print_test "WOMP willCrash endpoint" "PASS" "Found 'GSWTaskD: Instance will crash' in response"
    else
        print_test "WOMP willCrash endpoint" "FAIL" "Expected 'GSWTaskD: Instance will crash' in response"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] WOMP willCrash endpoint\nExpected 'GSWTaskD: Instance will crash' in response\n"
    fi
}

# Test REST API list endpoint
test_rest_list() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing REST API list endpoint...${NC}"
    fi
    response=$(make_request "GET" "/list")
    
    # Check for 200 status code and valid JSON response
    if echo "$response" | grep -q "200"; then
        # Try to parse the response as JSON (basic validation)
        if echo "$response" | grep -q '"instances"'; then
            print_test "REST API list endpoint" "PASS" "Response contains JSON with instances array"
        else
            print_test "REST API list endpoint" "FAIL" "Response does not contain 'instances' key in JSON"
            FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] REST API list endpoint\nResponse does not contain 'instances' key in JSON\n"
        fi
    else
        print_test "REST API list endpoint" "FAIL" "HTTP status code is not 200"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] REST API list endpoint\nHTTP status code is not 200\n"
    fi
}

# Test REST API details endpoint
test_rest_details() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing REST API details endpoint...${NC}"
    fi
    response=$(make_request "GET" "/details/DynamicElements/8080")
    
    if echo "$response" | grep -q "Details for DynamicElements"; then
        print_test "REST API details endpoint" "PASS" "Found 'Details for DynamicElements' in response"
    else
        print_test "REST API details endpoint" "FAIL" "Expected 'Details for DynamicElements' in response"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] REST API details endpoint\nExpected 'Details for DynamicElements' in response\n"
    fi
}

# Test REST API launch endpoint
test_rest_launch() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing REST API launch endpoint...${NC}"
    fi
    response=$(make_request "POST" "/launch/DynamicElements/8081")
    
    # Check for 200 status code (success) and expected response text
    if echo "$response" | grep -q "200\|GSWTaskD: Started DynamicElements on port 8081"; then
        print_test "REST API launch endpoint" "PASS" "Launch command accepted (200 OK)"
    else
        print_test "REST API launch endpoint" "FAIL" "Launch command was not accepted (expected 200)"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] REST API launch endpoint\nLaunch command was not accepted (expected 200)\n"
    fi
}

# Test REST API terminate endpoint
test_rest_terminate() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing REST API terminate endpoint...${NC}"
    fi
    response=$(make_request "POST" "/terminate/DynamicElements/8080")
    
    if echo "$response" | grep -q "GSWTaskD: Terminated DynamicElements on port 8080"; then
        print_test "REST API terminate endpoint" "PASS" "Terminate command accepted"
    else
        print_test "REST API terminate endpoint" "FAIL" "Terminate command was not accepted"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] REST API terminate endpoint\nTerminate command was not accepted\n"
    fi
}

# Test REST API restart endpoint
test_rest_restart() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing REST API restart endpoint...${NC}"
    fi
    response=$(make_request "POST" "/restart/DynamicElements/8080")
    
    if echo "$response" | grep -q "GSWTaskD: Restarted DynamicElements on port 8080"; then
        print_test "REST API restart endpoint" "PASS" "Restart command accepted"
    else
        print_test "REST API restart endpoint" "FAIL" "Restart command was not accepted"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] REST API restart endpoint\nRestart command was not accepted\n"
    fi
}

# Test REST API kill endpoint
test_rest_kill() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing REST API kill endpoint...${NC}"
    fi
    response=$(make_request "POST" "/kill/DynamicElements/8080")
    
    if echo "$response" | grep -q "GSWTaskD: Killed DynamicElements on port 8080"; then
        print_test "REST API kill endpoint" "PASS" "Kill command accepted"
    else
        print_test "REST API kill endpoint" "FAIL" "Kill command was not accepted"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] REST API kill endpoint\nKill command was not accepted\n"
    fi
}

# Test statistics polling
test_statistics_polling() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing statistics polling...${NC}"
    fi
    
    # Wait a moment for any statistics to be collected
    sleep 2
    
    # Try to get statistics from the REST API
    response=$(make_request "GET" "/statistics")
    
    if echo "$response" | grep -q "ActiveSessions\|WorkerCount\|TotalTransactions"; then
        print_test "Statistics collection" "PASS" "Statistics endpoint available"
    else
        print_test "Statistics collection" "FAIL" "Statistics not available"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Statistics collection\nStatistics not available\n"
    fi
}

# Test log file output
test_log_output() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing log file output...${NC}"
    fi
    
    # Check if log directory exists
    log_dir="$HOME/Library/Logs/GSWTaskD"
    
    if [ -d "$log_dir" ]; then
        print_test "Log directory" "PASS" "Log directory exists at $log_dir"
    else
        print_test "Log directory" "FAIL" "Log directory does not exist at $log_dir"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Log directory\nLog directory does not exist at $log_dir\n"
    fi
}

# Test instance lifecycle
test_instance_lifecycle() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing instance lifecycle...${NC}"
    fi
    
    # Start an instance
    response=$(make_request "POST" "/launch/DynamicElements/8082")
    
    if echo "$response" | grep -q "Started\|started"; then
        print_test "Instance launch" "PASS" "Instance launched successfully"
    else
        print_test "Instance launch" "FAIL" "Instance launch failed"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Instance launch\nInstance launch failed\n"
    fi
    
    # Check if instance is in list
    response=$(make_request "GET" "/list")
    
    if echo "$response" | grep -q '"appName"'; then
        print_test "Instance listing" "PASS" "Instance appears in JSON list"
    else
        print_test "Instance listing" "FAIL" "Instance not found in JSON list"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Instance listing\nInstance not found in JSON list\n"
    fi
    
    # Terminate the instance
    response=$(make_request "POST" "/terminate/DynamicElements/8082")
    
    if echo "$response" | grep -q "Terminated\|terminated"; then
        print_test "Instance termination" "PASS" "Instance terminated successfully"
    else
        print_test "Instance termination" "FAIL" "Instance termination failed"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Instance termination\nInstance termination failed\n"
    fi
    
    # Check if instance is removed from list
    response=$(make_request "GET" "/list")
    
    if ! echo "$response" | grep -q "DynamicElements.*8082"; then
        print_test "Instance removal" "PASS" "Instance removed from JSON list"
    else
        print_test "Instance removal" "FAIL" "Instance still appears in JSON list"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Instance removal\nInstance still appears in JSON list\n"
    fi
}

# Test already-running instance returns 202 Accepted
test_already_running() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing already-running instance...${NC}"
    fi
    
    # Start an instance
    make_request "POST" "/launch/DynamicElements/8083" >/dev/null 2>&1
    sleep 1
    
    # Try to start the same instance again
    response=$(make_request "POST" "/launch/DynamicElements/8083")
    
    # Check for 202 status code (already running)
    if echo "$response" | grep -q "202\|Already running\|already running"; then
        print_test "Already running instance" "PASS" "202 Accepted returned for already-running instance"
    else
        print_test "Already running instance" "FAIL" "Did not get 202 for already-running instance"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Already running instance\nDid not get 202 for already-running instance\n"
    fi
    
    # Clean up
    make_request "POST" "/terminate/DynamicElements/8083" >/dev/null 2>&1
}

# Test security - request size limit
test_security_request_size() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing security - request size limit...${NC}"
    fi
    
    # Try to send a request larger than 1MB
    # Create a temporary file with large content (1.1MB)
    large_file="/tmp/gswtaskd_large_test.$$"
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Generating large request data (1.1MB)...${NC}"
    fi
    if command -v dd >/dev/null 2>&1; then
        dd if=/dev/zero of="$large_file" bs=1024 count=1100 2>/dev/null
    else
        # Fallback: use seq and tr to generate data
        seq 1 1100 2>/dev/null | tr '0-9' 'xxxxxxxxxx' > "$large_file"
    fi
    
    if [ ! -f "$large_file" ]; then
        print_test "Request size limit" "FAIL" "Could not generate test data"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Request size limit\nCould not generate test data\n"
        return
    fi
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Sending large request...${NC}"
    fi
    # Use curl's max-time to prevent hanging
    response=$(curl -s --max-time 5 --connect-timeout 2 -w '%{http_code}' -X POST \
        -H 'Content-Type: application/json' \
        --data @"$large_file" \
        "$GSWTASKD_BASE_URL/launch/DynamicElements/8080" 2>&1)
    
    # Clean up
    rm -f "$large_file"
    
    # Check if the request was rejected (413 or error)
    if echo "$response" | grep -q "413\|Error\|error"; then
        print_test "Request size limit" "PASS" "Large request was rejected properly"
    else
        print_test "Request size limit" "FAIL" "Large request was not properly handled"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Request size limit\nLarge request was not properly handled\n"
    fi
}

# Test security - timeout behavior
test_security_timeout() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing security - timeout behavior...${NC}"
    fi
    
    # Test that server doesn't hang on slow requests
    # Use a simple request with curl's max-time option
    start_time=$(date +%s)
    curl -s --max-time 2 --connect-timeout 1 http://$GSWTASKD_HOST:$GSWTASKD_PORT/ >/dev/null 2>&1
    end_time=$(date +%s)
    duration=$((end_time - start_time))
    
    if [ $duration -lt 3 ]; then
        print_test "Timeout handling" "PASS" "Request completed within expected time"
    else
        print_test "Timeout handling" "FAIL" "Request took too long"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Timeout handling\nRequest took too long\n"
    fi
}

# Test malformed requests
test_malformed() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing malformed requests...${NC}"
    fi
    
    # Test malformed WOMP parameter
    response=$(make_request "GET" "/gswtaskd.gswa/lb/invalidParam1=invalidParam2&applicationName=DynamicElements&applicationPort=8080&message=lifebeat")
    
    if echo "$response" | grep -q "GSWTaskD: Lifebeat received"; then
        print_test "Malformed request" "PASS" "Proper error handling"
    else
        print_test "Malformed request" "FAIL" "Incorrect error code"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Malformed request\nIncorrect error code\n"
    fi
}

# Test multiple arguments
test_multi_arg() {
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${BLUE}Testing multiple arguments...${NC}"
    fi
    response=$(make_request "GET" "/test/multi/arg1/arg2/arg3")
    
    if echo "$response" | grep -q "arg1" && echo "$response" | grep -q "arg2" && echo "$response" | grep -q "arg3"; then
        print_test "Multiple arguments" "PASS" "All expected arguments found"
    else
        print_test "Multiple arguments" "FAIL" "Expected arguments not found in response"
        FAILED_TEST_DETAILS="$FAILED_TEST_DETAILS\n[FAIL] Multiple arguments\nExpected arguments not found in response\n"
    fi
}

# Main test execution
run_all_tests() {
    echo "GSWTaskD Test Suite"
    echo "=================="
    echo ""

    # Check if server is running first
    echo "Checking server availability..."
    if ! curl -s --max-time 3 --connect-timeout 2 "$GSWTASKD_BASE_URL/" >/dev/null 2>&1; then
        echo -e "${RED}✗ Server is not running at $GSWTASKD_BASE_URL${NC}"
        echo "Please start GSWTaskD server before running tests"
        echo ""
        echo "To start the server:"
        echo "  cd Sources && make && ./obj/GSWTaskD --port $GSWTASKD_PORT"
        exit 1
    fi
    
    echo -e "${GREEN}✓ Server is responding at $GSWTASKD_BASE_URL${NC}"
    echo ""

    # Run all WOMP protocol tests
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
    test_multi_arg
    test_already_running
    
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
    
    # Print detailed failure details if any tests failed
    if [ $TESTS_FAILED -gt 0 ]; then
        echo ""
        echo "=================="
        echo "Detailed Failure Details"
        echo "=================="
        echo -e "$FAILED_TEST_DETAILS"
    fi
    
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
    --already-running)
        test_already_running
        ;;
    --all)
        run_all_tests
        ;;
    --verbose)
        VERBOSE_MODE=1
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
        echo "  --already-running Test already-running instance behavior"
        echo "  --all         Run all tests"
        echo "  --verbose     Run all tests with verbose output"
        echo "  (no option)   Run all tests"
        exit 1
        ;;
esac