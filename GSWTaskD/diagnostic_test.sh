#!/bin/sh

# Simple diagnostic script to check GSWTaskD responses

GSWTASKD_HOST="${GSWTASKD_HOST:-localhost}"
GSWTASKD_PORT="${GSWTASKD_PORT:-1085}"
GSWTASKD_BASE_URL="http://${GSWTASKD_HOST}:${GSWTASKD_PORT}"

echo "Testing GSWTaskD endpoints..."
echo "=========================="

echo "1. Testing root endpoint:"
curl -s "$GSWTASKD_BASE_URL/" 
echo ""
echo "---"

echo "2. Testing health endpoint:"
curl -s "$GSWTASKD_BASE_URL/health"
echo ""
echo "---"

echo "3. Testing stats endpoint:"
curl -s "$GSWTASKD_BASE_URL/stats"
echo ""
echo "---"

echo "4. Testing WOMP endpoint:"
curl -s "$GSWTASKD_BASE_URL/womp?command=STATISTICS&app=MyApp&port=8080"
echo ""
echo "---"

echo "5. Testing lifebeat endpoint:"
curl -s "$GSWTASKD_BASE_URL/lifebeat?app=MyApp&port=8080"
echo ""
echo "---"

echo "Done!"