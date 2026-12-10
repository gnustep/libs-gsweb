#!/bin/sh

# GSWTaskD REST API Test Script
# Tests the REST API endpoints for instance management

# Configuration
GSWTASKD_HOST="${GSWTASKD_HOST:-localhost}"
GSWTASKD_PORT="${GSWTASKD_PORT:-1085}"
GSWTASKD_BASE_URL="http://${GSWTASKD_HOST}:${GSWTASKD_PORT}"

echo "GSWTaskD REST API Test Suite"
echo "=========================="
echo ""

# Test list endpoint
test_list() {
    echo "Testing list endpoint..."
    response=$(curl -s "$GSWTASKD_BASE_URL/list")
    
    if echo "$response" | grep -q "GSWTaskD Instance List"; then
        echo "✓ List endpoint working"
        echo "Response: $response"
    else
        echo "✗ List endpoint failed"
        echo "Response: $response"
    fi
    echo ""
}

# Test details endpoint
test_details() {
    echo "Testing details endpoint..."
    response=$(curl -s "$GSWTASKD_BASE_URL/details/DynamicElements/8080")
    
    if echo "$response" | grep -q "Details for DynamicElements"; then
        echo "✓ Details endpoint working"
        echo "Response: $response"
    else
        echo "✗ Details endpoint failed"
        echo "Response: $response"
    fi
    echo ""
}

# Test WOMP lifebeat first to create an instance
test_womp_lifebeat() {
    echo "Testing WOMP lifebeat (to create instance)..."
    response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=127.0.0.1&applicationPort=8080&message=lifebeat")
    
    if echo "$response" | grep -q "GSWTaskD: Lifebeat received"; then
        echo "✓ WOMP lifebeat received"
    else
        echo "✗ WOMP lifebeat failed"
        echo "Response: $response"
    fi
    echo ""
}

# Run all tests
run_all_tests() {
    echo "GSWTaskD REST API Test Suite"
    echo "=========================="
    echo ""
    
    # First send a WOMP command to create an instance
    test_womp_lifebeat
    
    # Then test the REST API endpoints
    test_list
    test_details
    
    echo "=========================="
    echo "All tests completed"
    echo "=========================="
}

# Run command line argument parsing
case "$1" in
    --list)
        test_list
        ;;
    --details)
        test_details
        ;;
    --lifebeat)
        test_womp_lifebeat
        ;;
    --all)
        run_all_tests
        ;;
    *)
        echo "Usage: $0 [option]"
        echo "Options:"
        echo "  --list          Test list endpoint"
        echo "  --details       Test details endpoint"
        echo "  --lifebeat      Test WOMP lifebeat"
        echo "  --all           Run all tests"
        echo "  (no option)     Run all tests"
        exit 1
        ;;
esac