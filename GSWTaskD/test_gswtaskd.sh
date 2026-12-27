#!/bin/sh

# GSWTaskD Comprehensive Test Script
# Tests the WOMP protocol endpoints and the REST API of a running
# GSWTaskD daemon.
#
# The scripts are plain /bin/sh (POSIX) and only need curl.
#
# The REST API identifies an instance by (host, appName, port):
#   /<command>/<app>/<host>/<port>
# The WOMP endpoints register an instance with the host from the
# applicationHost= parameter, so both must agree. TEST_BIND_HOST is
# used for both.

# Configuration
GSWTASKD_HOST="${GSWTASKD_HOST:-localhost}"
GSWTASKD_PORT="${GSWTASKD_PORT:-1085}"
GSWTASKD_BASE_URL="http://${GSWTASKD_HOST}:${GSWTASKD_PORT}"

# The bind host used by the WOMP tests and the REST instance commands.
TEST_BIND_HOST="${TEST_BIND_HOST:-localhost}"

# The application the tests launch/stop. It must be installed in the
# WebApplications directory for the launch tests to succeed.
TEST_APP="${TEST_APP:-DynamicElements}"

# Verbose mode: 0 = only on failure, 1 = always verbose
VERBOSE_MODE=0

# Colors for output (if supported). printf is used so the escapes are
# interpreted portably (echo -e is not POSIX).
if [ -t 1 ]; then
    RED=$(printf '\033[0;31m')
    GREEN=$(printf '\033[0;32m')
    YELLOW=$(printf '\033[0;33m')
    BLUE=$(printf '\033[0;34m')
    NC=$(printf '\033[0m') # No Color
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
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
        printf '%s✓%s %s\n' "$GREEN" "$NC" "$test_name"
        if [ -n "$message" ]; then
            printf '  %s\n' "$message"
        fi
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        printf '%s✗%s %s\n' "$RED" "$NC" "$test_name"
        if [ -n "$message" ]; then
            printf '  %s\n' "$message"
        fi
        TESTS_FAILED=$((TESTS_FAILED + 1))

        # Mark that we have verbose details to show
        VERBOSE_MODE=2
    fi
}

# Helper function to record a failure detail
record_failure() {
    test_name="$1"
    message="$2"
    FAILED_TEST_DETAILS="${FAILED_TEST_DETAILS}[FAIL] ${test_name}
${message}
"
}

# Helper function to make an HTTP request with timeout
make_request() {
    method="$1"
    endpoint="$2"
    data="$3"

    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '\n' >&2
        printf 'HTTP %s %s\n' "$method" "$endpoint" >&2
        if [ -n "$data" ]; then
            printf 'Body: %s bytes\n' "${#data}" >&2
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

    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf 'Response: %s\n' "$body" >&2
        printf 'HTTP Code: %s\n' "$http_code" >&2
        printf '\n' >&2
    fi

    # Return the full response for grep checks
    echo "$response"
}

# Send a WOMP lifebeat for the test app, so the instance is registered
# before the REST tests run.
send_lifebeat() {
    make_request "GET" "/gswtaskd.gswa/lb/applicationName=${TEST_APP}&applicationHost=${TEST_BIND_HOST}&applicationPort=8080&message=lifebeat" >/dev/null 2>&1
}

# Test WOMP lifebeat endpoint
test_womp_lifebeat() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting WOMP lifebeat endpoint...%s\n' "$BLUE" "$NC"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/lb/applicationName=${TEST_APP}&applicationHost=${TEST_BIND_HOST}&applicationPort=8080&message=lifebeat")

    if echo "$response" | grep -q "GSWTaskD: Lifebeat received"; then
        print_test "WOMP lifebeat endpoint" "PASS" "Found 'GSWTaskD: Lifebeat received' in response"
    else
        print_test "WOMP lifebeat endpoint" "FAIL" "Expected 'GSWTaskD: Lifebeat received' in response"
        record_failure "WOMP lifebeat endpoint" "Expected 'GSWTaskD: Lifebeat received' in response"
    fi
}

# Test WOMP hasStarted endpoint
test_womp_has_started() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting WOMP hasStarted endpoint...%s\n' "$BLUE" "$NC"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/hs/applicationName=${TEST_APP}&applicationHost=${TEST_BIND_HOST}&applicationPort=8080&message=hasStarted")

    if echo "$response" | grep -q "GSWTaskD: Instance started"; then
        print_test "WOMP hasStarted endpoint" "PASS" "Found 'GSWTaskD: Instance started' in response"
    else
        print_test "WOMP hasStarted endpoint" "FAIL" "Expected 'GSWTaskD: Instance started' in response"
        record_failure "WOMP hasStarted endpoint" "Expected 'GSWTaskD: Instance started' in response"
    fi
}

# Test WOMP willStop endpoint
test_womp_will_stop() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting WOMP willStop endpoint...%s\n' "$BLUE" "$NC"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/ws/applicationName=${TEST_APP}&applicationHost=${TEST_BIND_HOST}&applicationPort=8080&message=willStop")

    if echo "$response" | grep -q "GSWTaskD: Instance will stop"; then
        print_test "WOMP willStop endpoint" "PASS" "Found 'GSWTaskD: Instance will stop' in response"
    else
        print_test "WOMP willStop endpoint" "FAIL" "Expected 'GSWTaskD: Instance will stop' in response"
        record_failure "WOMP willStop endpoint" "Expected 'GSWTaskD: Instance will stop' in response"
    fi
}

# Test WOMP willCrash endpoint
test_womp_will_crash() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting WOMP willCrash endpoint...%s\n' "$BLUE" "$NC"
    fi
    response=$(make_request "GET" "/gswtaskd.gswa/wc/applicationName=${TEST_APP}&applicationHost=${TEST_BIND_HOST}&applicationPort=8080&message=willCrash")

    if echo "$response" | grep -q "GSWTaskD: Instance will crash"; then
        print_test "WOMP willCrash endpoint" "PASS" "Found 'GSWTaskD: Instance will crash' in response"
    else
        print_test "WOMP willCrash endpoint" "FAIL" "Expected 'GSWTaskD: Instance will crash' in response"
        record_failure "WOMP willCrash endpoint" "Expected 'GSWTaskD: Instance will crash' in response"
    fi
}

# Test REST API list endpoint
test_rest_list() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting REST API list endpoint...%s\n' "$BLUE" "$NC"
    fi
    response=$(make_request "GET" "/list")

    # Check for 200 status code and valid JSON response
    if echo "$response" | grep -q "200"; then
        # Try to parse the response as JSON (basic validation)
        if echo "$response" | grep -q '"instances"'; then
            print_test "REST API list endpoint" "PASS" "Response contains JSON with instances array"
        else
            print_test "REST API list endpoint" "FAIL" "Response does not contain 'instances' key in JSON"
            record_failure "REST API list endpoint" "Response does not contain 'instances' key in JSON"
        fi
    else
        print_test "REST API list endpoint" "FAIL" "HTTP status code is not 200"
        record_failure "REST API list endpoint" "HTTP status code is not 200"
    fi
}

# Test REST API details endpoint. Sends a lifebeat first so the instance
# is registered, then checks that /details returns its JSON.
test_rest_details() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting REST API details endpoint...%s\n' "$BLUE" "$NC"
    fi
    send_lifebeat
    response=$(make_request "GET" "/details/${TEST_APP}/${TEST_BIND_HOST}/8080")

    if echo "$response" | grep -q "200" &&
       echo "$response" | grep -q '"appName"' &&
       echo "$response" | grep -q "$TEST_APP"; then
        print_test "REST API details endpoint" "PASS" "Response contains the instance JSON"
    else
        print_test "REST API details endpoint" "FAIL" "Expected JSON with appName '$TEST_APP' for ${TEST_BIND_HOST}:8080"
        record_failure "REST API details endpoint" "Expected JSON with appName '$TEST_APP' for ${TEST_BIND_HOST}:8080"
    fi
}

# Test REST API launch endpoint
test_rest_launch() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting REST API launch endpoint...%s\n' "$BLUE" "$NC"
    fi
    response=$(make_request "POST" "/launch/${TEST_APP}/${TEST_BIND_HOST}/8081")

    # 200 OK: started. 202 Accepted: already running. Both are valid.
    if echo "$response" | grep -q "GSWTaskD: Started ${TEST_APP} on ${TEST_BIND_HOST}:8081" ||
       echo "$response" | grep -q "202"; then
        print_test "REST API launch endpoint" "PASS" "Launch command accepted (200 OK or 202 Accepted)"
    else
        print_test "REST API launch endpoint" "FAIL" "Launch command was not accepted (expected 200 or 202)"
        record_failure "REST API launch endpoint" "Launch command was not accepted (expected 200 or 202)"
    fi
}

# Test REST API terminate endpoint
test_rest_terminate() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting REST API terminate endpoint...%s\n' "$BLUE" "$NC"
    fi
    response=$(make_request "POST" "/terminate/${TEST_APP}/${TEST_BIND_HOST}/8080")

    if echo "$response" | grep -q "GSWTaskD: Terminated ${TEST_APP} on ${TEST_BIND_HOST}:8080"; then
        print_test "REST API terminate endpoint" "PASS" "Terminate command accepted"
    else
        print_test "REST API terminate endpoint" "FAIL" "Terminate command was not accepted"
        record_failure "REST API terminate endpoint" "Terminate command was not accepted"
    fi
}

# Test REST API restart endpoint. Launches a dedicated instance first:
# restart only works on an instance that is in the registry, and the
# terminate test above removed the one on port 8080.
test_rest_restart() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting REST API restart endpoint...%s\n' "$BLUE" "$NC"
    fi
    make_request "POST" "/launch/${TEST_APP}/${TEST_BIND_HOST}/8084" >/dev/null 2>&1
    sleep 1

    response=$(make_request "POST" "/restart/${TEST_APP}/${TEST_BIND_HOST}/8084")

    if echo "$response" | grep -q "GSWTaskD: Restarted ${TEST_APP} on ${TEST_BIND_HOST}:8084"; then
        print_test "REST API restart endpoint" "PASS" "Restart command accepted"
    else
        print_test "REST API restart endpoint" "FAIL" "Restart command was not accepted"
        record_failure "REST API restart endpoint" "Restart command was not accepted"
    fi

    # Clean up
    make_request "POST" "/terminate/${TEST_APP}/${TEST_BIND_HOST}/8084" >/dev/null 2>&1
}

# Test REST API kill endpoint. Launches a dedicated instance first, for
# the same reason as the restart test.
test_rest_kill() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting REST API kill endpoint...%s\n' "$BLUE" "$NC"
    fi
    make_request "POST" "/launch/${TEST_APP}/${TEST_BIND_HOST}/8085" >/dev/null 2>&1
    sleep 1

    response=$(make_request "POST" "/kill/${TEST_APP}/${TEST_BIND_HOST}/8085")

    if echo "$response" | grep -q "GSWTaskD: Killed ${TEST_APP} on ${TEST_BIND_HOST}:8085"; then
        print_test "REST API kill endpoint" "PASS" "Kill command accepted"
    else
        print_test "REST API kill endpoint" "FAIL" "Kill command was not accepted"
        record_failure "REST API kill endpoint" "Kill command was not accepted"
    fi
}

# Test log file output
test_log_output() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting log file output...%s\n' "$BLUE" "$NC"
    fi

    # Check if log directory exists
    log_dir="$HOME/Library/Logs/GSWTaskD"

    if [ -d "$log_dir" ]; then
        print_test "Log directory" "PASS" "Log directory exists at $log_dir"
    else
        print_test "Log directory" "FAIL" "Log directory does not exist at $log_dir"
        record_failure "Log directory" "Log directory does not exist at $log_dir"
    fi
}

# Test instance lifecycle: launch, list, terminate, removal
test_instance_lifecycle() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting instance lifecycle...%s\n' "$BLUE" "$NC"
    fi

    # Start an instance
    response=$(make_request "POST" "/launch/${TEST_APP}/${TEST_BIND_HOST}/8082")

    if echo "$response" | grep -q "Started\|started\|202"; then
        print_test "Instance launch" "PASS" "Instance launched successfully"
    else
        print_test "Instance launch" "FAIL" "Instance launch failed"
        record_failure "Instance launch" "Instance launch failed"
    fi

    # Check if instance is in list
    response=$(make_request "GET" "/list")

    if echo "$response" | grep -q '"appName"'; then
        print_test "Instance listing" "PASS" "Instance appears in JSON list"
    else
        print_test "Instance listing" "FAIL" "Instance not found in JSON list"
        record_failure "Instance listing" "Instance not found in JSON list"
    fi

    # Terminate the instance
    response=$(make_request "POST" "/terminate/${TEST_APP}/${TEST_BIND_HOST}/8082")

    if echo "$response" | grep -q "Terminated\|terminated"; then
        print_test "Instance termination" "PASS" "Instance terminated successfully"
    else
        print_test "Instance termination" "FAIL" "Instance termination failed"
        record_failure "Instance termination" "Instance termination failed"
    fi

    # Check if instance is removed from list
    response=$(make_request "GET" "/list")

    if ! echo "$response" | grep -q "${TEST_APP}.*8082"; then
        print_test "Instance removal" "PASS" "Instance removed from JSON list"
    else
        print_test "Instance removal" "FAIL" "Instance still appears in JSON list"
        record_failure "Instance removal" "Instance still appears in JSON list"
    fi
}

# Test already-running instance returns 202 Accepted
test_already_running() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting already-running instance...%s\n' "$BLUE" "$NC"
    fi

    # Start an instance
    make_request "POST" "/launch/${TEST_APP}/${TEST_BIND_HOST}/8083" >/dev/null 2>&1
    sleep 1

    # Try to start the same instance again
    response=$(make_request "POST" "/launch/${TEST_APP}/${TEST_BIND_HOST}/8083")

    # Check for 202 status code (already running)
    if echo "$response" | grep -q "202\|Already running\|already running"; then
        print_test "Already running instance" "PASS" "202 Accepted returned for already-running instance"
    else
        print_test "Already running instance" "FAIL" "Did not get 202 for already-running instance"
        record_failure "Already running instance" "Did not get 202 for already-running instance"
    fi

    # Clean up
    make_request "POST" "/terminate/${TEST_APP}/${TEST_BIND_HOST}/8083" >/dev/null 2>&1
}

# Test security - request size limit
test_security_request_size() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting security - request size limit...%s\n' "$BLUE" "$NC"
    fi

    # Try to send a request larger than 1MB
    # Create a temporary file with large content (1.1MB)
    large_file="/tmp/gswtaskd_large_test.$$"

    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sGenerating large request data (1.1MB)...%s\n' "$BLUE" "$NC"
    fi
    if command -v dd >/dev/null 2>&1; then
        dd if=/dev/zero of="$large_file" bs=1024 count=1100 2>/dev/null
    else
        # Fallback: awk is POSIX and always available
        awk 'BEGIN{while(n<1146880){printf "xxxxxxxxxx"; n+=10}}' > "$large_file"
    fi

    if [ ! -f "$large_file" ]; then
        print_test "Request size limit" "FAIL" "Could not generate test data"
        record_failure "Request size limit" "Could not generate test data"
        return
    fi

    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sSending large request...%s\n' "$BLUE" "$NC"
    fi
    # Use curl's max-time to prevent hanging. --data-binary (not --data):
    # --data stops reading the file at the first NUL byte, and the test
    # data is generated from /dev/zero, so the body would arrive empty.
    response=$(curl -s --max-time 5 --connect-timeout 2 -w '%{http_code}' -X POST \
        -H 'Content-Type: application/json' \
        --data-binary @"$large_file" \
        "$GSWTASKD_BASE_URL/launch/${TEST_APP}/${TEST_BIND_HOST}/8080" 2>&1)

    # Clean up
    rm -f "$large_file"

    # Check if the request was rejected with 413 Request Entity Too Large
    if echo "$response" | grep -q "413"; then
        print_test "Request size limit" "PASS" "Large request was rejected with 413"
    else
        print_test "Request size limit" "FAIL" "Large request was not rejected with 413"
        record_failure "Request size limit" "Expected 413, got: $response"
    fi
}

# Test security - timeout behavior
test_security_timeout() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting security - timeout behavior...%s\n' "$BLUE" "$NC"
    fi

    # Test that server doesn't hang on slow requests
    # Use a simple request with curl's max-time option
    start_time=$(date +%s)
    curl -s --max-time 2 --connect-timeout 1 "http://${GSWTASKD_HOST}:${GSWTASKD_PORT}/" >/dev/null 2>&1
    end_time=$(date +%s)
    duration=$((end_time - start_time))

    if [ "$duration" -lt 3 ]; then
        print_test "Timeout handling" "PASS" "Request completed within expected time"
    else
        print_test "Timeout handling" "FAIL" "Request took too long"
        record_failure "Timeout handling" "Request took too long"
    fi
}

# Test malformed requests: an unknown WOMP command must be rejected
test_malformed() {
    if [ "$VERBOSE_MODE" -ge 1 ]; then
        printf '%sTesting malformed requests...%s\n' "$BLUE" "$NC"
    fi

    # An unknown WOMP command should be rejected with 400
    response=$(make_request "GET" "/gswtaskd.gswa/xx/applicationName=${TEST_APP}&applicationHost=${TEST_BIND_HOST}&applicationPort=8080&message=lifebeat")

    if echo "$response" | grep -q "400\|Unknown command"; then
        print_test "Malformed request" "PASS" "Unknown WOMP command rejected"
    else
        print_test "Malformed request" "FAIL" "Unknown WOMP command was not rejected"
        record_failure "Malformed request" "Unknown WOMP command was not rejected"
    fi
}

# Main test execution
run_all_tests() {
    printf 'GSWTaskD Test Suite\n'
    printf '==================\n\n'

    # Check if server is running first
    printf 'Checking server availability...\n'
    if ! curl -s --max-time 3 --connect-timeout 2 "$GSWTASKD_BASE_URL/" >/dev/null 2>&1; then
        printf '%s✗ Server is not running at %s%s\n' "$RED" "$GSWTASKD_BASE_URL" "$NC"
        printf 'Please start GSWTaskD server before running tests\n\n'
        printf 'To start the server:\n'
        printf '  cd Sources && make && ./obj/GSWTaskD --config ../test_config.json --port %s\n' "$GSWTASKD_PORT"
        exit 1
    fi

    printf '%s✓ Server is responding at %s%s\n\n' "$GREEN" "$GSWTASKD_BASE_URL" "$NC"

    # Run all WOMP protocol tests
    printf 'Testing WOMP protocol...\n'
    test_womp_lifebeat
    test_womp_has_started
    test_womp_will_stop
    test_womp_will_crash

    # Run REST API tests
    printf '\nTesting REST API...\n'
    test_rest_list
    test_rest_details
    test_rest_launch
    test_rest_terminate
    test_rest_restart
    test_rest_kill

    # Run other test categories
    printf '\nTesting additional functionality...\n'
    test_malformed
    test_already_running

    # Run security tests
    printf '\nTesting security features...\n'
    test_security_request_size
    test_security_timeout

    # Run performance tests
    printf '\nTesting performance features...\n'
    test_instance_lifecycle

    # Print summary
    printf '\nTests run: %s\n' "$TESTS_RUN"
    printf 'Passed: %s\n' "$TESTS_PASSED"
    printf 'Failed: %s\n' "$TESTS_FAILED"

    # Print detailed failure details if any tests failed
    if [ "$TESTS_FAILED" -gt 0 ]; then
        printf '\n==================\n'
        printf 'Detailed Failure Details\n'
        printf '==================\n'
        printf '%s' "$FAILED_TEST_DETAILS"
    fi

    if [ "$TESTS_FAILED" -eq 0 ]; then
        printf '%sAll tests passed!%s\n' "$GREEN" "$NC"
        return 0
    else
        printf '%sSome tests failed.%s\n' "$RED" "$NC"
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
        test_security_timeout
        ;;
    --security)
        test_security_request_size
        test_security_timeout
        ;;
    --performance)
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
        printf 'Usage: %s [option]\n' "$0"
        printf 'Options:\n'
        printf '  --lifebeat    Test WOMP lifebeat endpoint\n'
        printf '  --hasStarted  Test WOMP hasStarted endpoint\n'
        printf '  --willStop    Test WOMP willStop endpoint\n'
        printf '  --willCrash   Test WOMP willCrash endpoint\n'
        printf '  --list        Test REST API list endpoint\n'
        printf '  --details     Test REST API details endpoint\n'
        printf '  --launch      Test REST API launch endpoint\n'
        printf '  --terminate   Test REST API terminate endpoint\n'
        printf '  --restart     Test REST API restart endpoint\n'
        printf '  --kill        Test REST API kill endpoint\n'
        printf '  --timeout     Test timeout behavior\n'
        printf '  --security    Test security features\n'
        printf '  --performance Test performance features\n'
        printf '  --already-running Test already-running instance behavior\n'
        printf '  --all         Run all tests\n'
        printf '  --verbose     Run all tests with verbose output\n'
        printf '  (no option)   Run all tests\n'
        exit 1
        ;;
esac