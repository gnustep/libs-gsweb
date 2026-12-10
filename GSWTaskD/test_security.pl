#!/usr/bin/perl
use strict;
use warnings;
use IO::Socket;

my $host = "localhost";
my $port = 1085;

print "GSWTaskD Security Test Program\n";
print "=============================\n\n";

# Test 1: Slowloris attack - send partial request and hold connection open
print "Test 1: Slowloris attack (partial request, hold connection)\n";
test_slowloris($host, $port);

# Test 2: Large request body (should be rejected with 413)
print "Test 2: Large request body (should get 413)\n";
test_large_request($host, $port);

# Test 3: Malformed request (should get 400)
print "Test 3: Malformed request (should get 400)\n";
test_malformed_request($host, $port);

# Test 4: Timeout test - connect but don't send data
print "Test 4: Timeout test (connect but don't send data)\n";
test_timeout($host, $port);

# Test 5: Rapid connection attempts
print "Test 5: Rapid connection attempts\n";
test_rapid_connections($host, $port);

sub test_slowloris {
    my ($host, $port) = @_;
    
    my $sock = IO::Socket::INET->new(
        PeerAddr => $host,
        PeerPort => $port,
        Proto => "tcp"
    );
    
    unless ($sock) {
        print "  Failed to connect: $!\n";
        return;
    }
    
    # Send partial request and hold connection
    my $partial = "GET /gswtaskd.gswa/lb/applicationName=test HTTP/1.1\r\n";
    print $sock $partial;
    
    # Wait a bit without sending more data
    select(undef, undef, undef, 2);
    
    # Try to send more data
    my $more = "Host: evil.com\r\n";
    print $sock $more;
    
    # Close without completing request
    close($sock);
    
    print "  Sent partial request and held connection\n";
}

sub test_large_request {
    my ($host, $port) = @_;
    
    my $sock = IO::Socket::INET->new(
        PeerAddr => $host,
        PeerPort => $port,
        Proto => "tcp"
    );
    
    unless ($sock) {
        print "  Failed to connect: $!\n";
        return;
    }
    
    # Send a request larger than 1MB
    my $large_data = "A" x 2000000;  # 2MB
    my $request = "GET /gswtaskd.gswa/lb/applicationName=$large_data HTTP/1.1\r\n";
    $request .= "Host: evil.com\r\n";
    $request .= "Content-Length: 0\r\n";
    $request .= "\r\n";
    
    print $sock $request;
    
    my $response = "";
    my $data;
    sysread($sock, $data, 1024);
    $response .= $data;
    
    if ($response =~ /413/) {
        print "  Correctly rejected large request (413)\n";
    } else {
        print "  FAILED: Did not reject large request\n";
    }
    
    close($sock);
}

sub test_malformed_request {
    my ($host, $port) = @_;
    
    my $sock = IO::Socket::INET->new(
        PeerAddr => $host,
        PeerPort => $port,
        Proto => "tcp"
    );
    
    unless ($sock) {
        print "  Failed to connect: $!\n";
        return;
    }
    
    # Send completely malformed request
    my $request = "INVALID\r\n\r\n";
    print $sock $request;
    
    my $response = "";
    my $data;
    sysread($sock, $data, 1024);
    $response .= $data;
    
    if ($response =~ /400/) {
        print "  Correctly rejected malformed request (400)\n";
    } else {
        print "  FAILED: Did not reject malformed request\n";
    }
    
    close($sock);
}

sub test_timeout {
    my ($host, $port) = @_;
    
    my $sock = IO::Socket::INET->new(
        PeerAddr => $host,
        PeerPort => $port,
        Proto => "tcp"
    );
    
    unless ($sock) {
        print "  Failed to connect: $!\n";
        return;
    }
    
    # Connect but don't send any data
    print "  Connected but not sending data, waiting for timeout...\n";
    
    # Wait for timeout (should be 10 seconds based on your implementation)
    select(undef, undef, undef, 12);
    
    # Try to read response
    my $response = "";
    my $data;
    eval {
        sysread($sock, $data, 1024);
        $response .= $data;
    };
    
    if ($response =~ /408/) {
        print "  Correctly timed out (408)\n";
    } else {
        print "  FAILED: Did not timeout properly\n";
    }
    
    close($sock);
}

sub test_rapid_connections {
    my ($host, $port) = @_;
    
    my @sockets;
    my $success_count = 0;
    
    # Try to create many rapid connections
    for my $i (1..10) {
        my $sock = IO::Socket::INET->new(
            PeerAddr => $host,
            PeerPort => $port,
            Proto => "tcp"
        );
        
        if ($sock) {
            push @sockets, $sock;
            $success_count++;
            
            # Send partial request
            my $request = "GET /gswtaskd.gswa/lb/applicationName=test$i HTTP/1.1\r\n";
            print $sock $request;
        }
    }
    
    print "  Created $success_count rapid connections\n";
    
    # Close all connections
    foreach my $sock (@sockets) {
        close($sock);
    }
}

print "\nTest program completed\n";
