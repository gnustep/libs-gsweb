#!/bin/sh

# GSWTaskD Test Runner
# This script helps you run the GSWTaskD tests

echo "GSWTaskD Test Runner"
echo "==================="
echo ""

# Check if GSWTaskD is running
if ! curl -s --connect-timeout 2 http://localhost:1085/ >/dev/null 2>&1; then
    echo "❌ GSWTaskD server is not running on port 1085"
    echo ""
    echo "To start GSWTaskD server:"
    echo "  cd Sources"
    echo "  make"
    echo "  ./obj/GSWTaskD --config ../test_config.json --port 1085"
    echo ""
    echo "Or run in background:"
    echo "  ./obj/GSWTaskD --config ../test_config.json --port 1085 &"
    echo ""
    exit 1
fi

echo "✅ GSWTaskD server is running on port 1085"
echo ""

# Run the actual tests
cd "$(dirname "$0")"
./test_gswtaskd.sh "$@"