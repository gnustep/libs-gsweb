#!/bin/sh

# GSWTaskD WOMP Protocol Test Script
# Tests the WebObjects Monitor Protocol functionality

# Configuration
GSWTASKD_HOST="${GSWTASKD_HOST:-localhost}"
GSWTASKD_PORT="${GSWTASKD_PORT:-1085}"
GSWTASKD_BASE_URL="http://${GSWTASKD_HOST}:${GSWTASKD_PORT}"

echo "GSWTaskD WOMP Protocol Test Suite"
echo "==============================="
echo ""

# Test WOMP lifebeat endpoint
test_lifebeat() {
    echo "Testing WOMP lifebeat endpoint..."
    response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=lifebeat")
    
    if echo "$response" | grep -q "GSWTaskD: Lifebeat received"; then
        echo "✓ Lifebeat endpoint working"
    else
        echo "✗ Lifebeat endpoint failed"
        echo "  Response: $response"
    fi
    echo ""
}

# Test WOMP hasStarted endpoint
test_has_started() {
    echo "Testing WOMP hasStarted endpoint..."
    response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=hasStarted")
    
    if echo "$response" | grep -q "GSWTaskD: HasStarted received"; then
        echo "✓ HasStarted endpoint working"
    else
        echo "✗ HasStarted endpoint failed"
        echo "  Response: $response"
    fi
    echo ""
}

# Test WOMP willStop endpoint
test_will_stop() {
    echo "Testing WOMP willStop endpoint..."
    response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=willStop")
    
    if echo "$response" | grep -q "GSWTaskD: WillStop received"; then
        echo "✓ WillStop endpoint working"
    else
        echo "✗ WillStop endpoint failed"
        echo "  Response: $response"
    fi
    echo ""
}

# Test WOMP willCrash endpoint
test_will_crash() {
    echo "Testing WOMP willCrash endpoint..."
    response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=willCrash")
    
    if echo "$response" | grep -q "GSWTaskD: WillCrash received"; then
        echo "✓ WillCrash endpoint working"
    else
        echo "✗ WillCrash endpoint failed"
        echo "  Response: $response"
    fi
    echo ""
}

# Test WOMP configuration commands
test_womp_commands() {
    echo "Testing WOMP commands..."
    
    # Test START command
    response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=START")
    if echo "$response" | grep -q "GSWTaskD: START received"; then
        echo "✓ START command working"
    else
        echo "✗ START command failed"
        echo "  Response: $response"
    fi
    
    # Test STOP command
    response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=STOP")
    if echo "$response" | grep -q "GSWTaskD: STOP received"; then
        echo "✓ STOP command working"
    else
        echo "✗ STOP command failed"
        echo "  Response: $response"
    fi
    echo ""
}

# Run all tests
run_all_tests() {
    echo "GSWTaskD WOMP Protocol Test Suite"
    echo "==============================="
    echo ""
    
    test_lifebeat
    test_has_started
    test_will_stop
    test_will_crash
    test_womp_commands
    
    echo "==============================="
    echo "All WOMP protocol tests completed"
    echo "==============================="
}

# Run command line argument parsing
case "$1" in
    --lifebeat)
        test_lifebeat
        ;;
    --hasStarted|--has-started)
        test_has_started
        ;;
    --willStop|--will-stop)
        test_will_stop
        ;;
    --willCrash|--will-crash)
        test_will_crash
        ;;
    --commands)
        test_womp_commands
        ;;
    --all)
        run_all_tests
        ;;
    *)
        echo "Usage: $0 [option]"
        echo "Options:"
        echo "  --lifebeat    Test lifebeat endpoint"
        echo "  --hasStarted  Test hasStarted endpoint"
        echo "  --willStop    Test willStop endpoint"
        echo "  --willCrash   Test willCrash endpoint"
        echo "  --commands    Test all WOMP commands"
        echo "  --all         Run all tests"
        echo "  (no option)   Run all tests"
        exit 1
        ;;
esac