#!/bin/sh

# Simple test to check if GSWTaskD is working without deadlocks

GSWTASKD_HOST="${GSWTASKD_HOST:-localhost}"
GSWTASKD_PORT="${GSWTASKD_PORT:-1085}"
GSWTASKD_BASE_URL="http://${GSWTASKD_HOST}:${GSWTASKD_PORT}"

echo "Testing GSWTaskD basic functionality..."
echo "====================================="

# Test 1: Server health
echo "1. Testing server health..."
if curl -s --connect-timeout 2 "$GSWTASKD_BASE_URL/" >/dev/null 2>&1; then
    echo "✅ Server is responding"
else
    echo "❌ Server is not running at $GSWTASKD_BASE_URL"
    exit 1
fi

# Test 2: List endpoint
echo "2. Testing list endpoint..."
response=$(curl -s "$GSWTASKD_BASE_URL/list")
if echo "$response" | grep -q "GSWTaskD Instance List"; then
    echo "✅ List endpoint works"
else
    echo "❌ List endpoint failed"
fi

# Test 3: WOMP lifebeat
echo "3. Testing WOMP lifebeat..."
response=$(curl -s "$GSWTASKD_BASE_URL/gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=localhost&applicationPort=8080&message=lifebeat")
if echo "$response" | grep -q "GSWTaskD: Lifebeat received"; then
    echo "✅ WOMP lifebeat works"
else
    echo "❌ WOMP lifebeat failed"
fi

# Test 4: REST API details (should handle missing instance gracefully)
echo "4. Testing REST API details..."
response=$(curl -s "$GSWTASKD_BASE_URL/details/DynamicElements/8080")
if echo "$response" | grep -q "Details for DynamicElements\|not found\|Not found"; then
    echo "✅ Details endpoint responds"
else
    echo "❌ Details endpoint failed"
fi

echo ""
echo "Basic functionality test completed"