#!/bin/sh

# Simple test to verify verbose output is working

# Colors for output
if [ -t 1 ]; then
    CYAN='\033[0;36m'
    NC='\033[0m'
else
    CYAN=''
    NC=''
fi

VERBOSE_MODE=1

# Helper function to make HTTP request with timeout
make_request() {
    method="$1"
    endpoint="$2"
    data="$3"
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo "" >&2
        echo -e "${CYAN}HTTP $method $endpoint${NC}" >&2
        if [ -n "$data" ]; then
            echo -e "${CYAN}Body: ${#data} bytes${NC}" >&2
        fi
    fi
    
    cmd="curl -s --max-time 5 --connect-timeout 2 -w '\n%{http_code}' -X $method"
    
    if [ -n "$data" ]; then
        cmd="$cmd -H 'Content-Type: application/json' -d '$data'"
    fi
    
    cmd="$cmd 'http://localhost:1085$endpoint'"
    
    response=$(eval $cmd 2>&1)
    http_code=$(echo "$response" | tail -n1)
    body=$(echo "$response" | sed '$d')
    
    if [ $VERBOSE_MODE -ge 1 ]; then
        echo -e "${CYAN}Response: $body${NC}" >&2
        echo -e "${CYAN}HTTP Code: $http_code${NC}" >&2
        echo "" >&2
    fi
    
    # Return the full response for grep checks
    echo "$response"
}

echo "Testing verbose output..."
response=$(make_request "GET" "/list")
echo "Final result: $response"
