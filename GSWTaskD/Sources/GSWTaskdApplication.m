/** GSWTaskdApplication.m - <title>GSWTaskD: Class GSWTaskdApplication</title>

   Copyright (C) 2026 Free Software Foundation, Inc.
   
   Written by:	David Wetzel <dave@turbocat.de>
   Date: 	Dec 2026

   <abstract></abstract>

   This file is part of the GNUstep Web Library.

   <license>
   This library is free software; you can redistribute it and/or
   modify it under the terms of the GNU Library General Public
   License as published by the Free Software Foundation; either
   version 2 of the License, or (at your option) any later version.
   
   This library is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   Library General Public License for more details.
   
   You should have received a copy of the GNU Library General Public
   License along with this library; if not, write to the Free
   Software Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.
   </license>
*/

#import "GSWTaskdApplication.h"
#import "GSWLocalMonitor.h"
#import "GSWTaskdWOMPHandler.h"
#import "GSWTaskdRESTHandler.h"
#import "HTTPStatusCodes.h"
#import <Foundation/NSFileHandle.h>
#import <Foundation/NSLock.h>

@interface GSWTaskdConnection : NSObject
{
@public
    NSFileHandle *handle;
    NSMutableData *buffer;
    NSTimer *timeout;
}
@end

@implementation GSWTaskdConnection
- (void)dealloc 
{ 
    [handle release]; 
    [buffer release]; 
    if (timeout) {
        [timeout invalidate]; 
        [timeout release]; 
    }
    [super dealloc]; 
} 
@end

@implementation GSWTaskdApplication

static const int defaultPort = 1085;

/* Maximum total number of bytes accepted for an HTTP request, including
   the request line, headers, terminator, and body. */
static const unsigned long maxRequestSize = 1048576; // 1 MB

- (id)init
{
    self = [super init];
    if (self) {
        _selfLock = [[NSLock alloc] init];
        _listeningThreads = [[NSMutableArray alloc] init];
        _siteConfig = [[NSMutableDictionary alloc] init];
        _connections = [[NSMutableDictionary alloc] init];
        _isRunning = NO;
        
        // Create the monitor
        _monitor = [[GSWLocalMonitor alloc] init];
        
        // Default site configuration path
        ASSIGN(_siteConfigPath, @"~/.GNUstep/GSWebTaskd/siteConfig.plist");
    }
    return self;
}

- (GSWLocalMonitor *)monitor
{
    return _monitor;
}

- (void)start
{
    [_selfLock lock];
    
    if (_isRunning) {
        [_selfLock unlock];
        return;
    }
    
    // Load site configuration
    [self loadSiteConfig:_siteConfigPath];
    
    // Create and bind server socket
    NSFileHandle *serverHandle = [NSFileHandle fileHandleAsServerAtAddress:@"127.0.0.1"
                                                                    service:[NSString stringWithFormat:@"%d", defaultPort]
                                                                   protocol:@"tcp"];
    if (!serverHandle) {
        [self logError:[NSString stringWithFormat:@"Could not bind to server socket on port %d", defaultPort]];
        [_selfLock unlock];
        return;
    }
    
    _serverFileHandle = serverHandle;
    [_listeningThreads addObject:serverHandle];
    
    // Set up notification for new connections
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(announceNewConnection:)
                                                 name:NSFileHandleConnectionAcceptedNotification
                                               object:_serverFileHandle];

    // Start accepting connections
    [_serverFileHandle acceptConnectionInBackgroundAndNotify];
    
    // Start statistics polling
    [_monitor startStatisticsPolling];
    
    _isRunning = YES;
    [_selfLock unlock];
    
    NSLog(@"GSWeb Task Daemon started on port %d", defaultPort);
}

- (void)announceNewConnection:(NSNotification *)notification
{
    NSFileHandle *listenHandle = [notification object];
    NSFileHandle *inStream = [[notification userInfo] 
        objectForKey:NSFileHandleNotificationFileHandleItem];
    
    [listenHandle acceptConnectionInBackgroundAndNotify];
    if (inStream == nil) return;
    
    GSWTaskdConnection *conn = [[[GSWTaskdConnection alloc] init] autorelease];
    conn->handle = [inStream retain];
    conn->buffer = [[NSMutableData alloc] init];
    conn->timeout = [[NSTimer scheduledTimerWithTimeInterval:10.0
                                                      target:self
                                                    selector:@selector(connectionTimedOut:)
                                                    userInfo:conn
                                                     repeats:NO] retain];
    [_connections setObject:conn forKey:[NSValue valueWithNonretainedObject:inStream]];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
        selector:@selector(connectionDidRead:)
            name:NSFileHandleReadCompletionNotification
          object:inStream];
    [inStream readInBackgroundAndNotify];
}

- (void)stop
{
    [_selfLock lock];
    
    _isRunning = NO;
    
    [_selfLock unlock];
}

- (void)loadSiteConfig:(NSString *)configPath
{
    // Implementation for loading site configuration
    // This would parse plist and configure instance settings
}

- (void)saveSiteConfig:(NSString *)configPath
{
    // Implementation for saving site configuration
    // This would write current settings to plist
}

- (void)connectionDidRead:(NSNotification *)note
{
    NSFileHandle *fh = [note object];
    NSData *chunk = [[note userInfo] objectForKey:NSFileHandleNotificationDataItem];
    GSWTaskdConnection *conn = [_connections objectForKey:[NSValue valueWithNonretainedObject:fh]];
    if (conn == nil) return;

    if ([chunk length] == 0) {            // peer closed
        [self finishConnection:fh];
        return;
    }

    /* Check the incoming chunk before buffering it. A request larger than
       the configured limit must not be read into memory first. */
    if (([conn->buffer length] + [chunk length]) > maxRequestSize) {
        [self sendError:HTTP_REQUEST_ENTITY_TOO_LARGE
                                message:@"Request Entity Too Large"
                         toConnection:fh];
        [self finishConnection:fh];
        return;
    }

    [conn->buffer appendData:chunk];

    /* Have we received the full header block? */
    NSData *terminator = [@"\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    NSRange terminatorRange = [conn->buffer rangeOfData:terminator
                                                 options:(NSDataSearchOptions)0
                                                 range:NSMakeRange(0, [conn->buffer length])];
    if (terminatorRange.location != NSNotFound) {
        [self processRequestData:conn->buffer onConnection:fh];
        [self finishConnection:fh];
    } else {
        [fh readInBackgroundAndNotify];   // keep reading
    }
}

- (void)connectionTimedOut:(NSTimer *)timer
{
    GSWTaskdConnection *conn = [timer userInfo];
    if (conn) {
        [self sendError:HTTP_REQUEST_TIMEOUT message:@"Request Timeout" toConnection:conn->handle];
        [self finishConnection:conn->handle];
    }
}

- (void)finishConnection:(NSFileHandle *)connection
{
    // Find and remove the connection object for this file handle
    NSValue *key = [NSValue valueWithNonretainedObject:connection];
    GSWTaskdConnection *conn = [_connections objectForKey:key];
    
    if (conn) {
        [conn->timeout invalidate];
        [conn->timeout release];
        [_connections removeObjectForKey:key];
        [[NSNotificationCenter defaultCenter] removeObserver:self
            name:NSFileHandleReadCompletionNotification object:connection];
        [connection closeFile];
    }
}

- (void)processRequestData:(NSData *)requestData onConnection:(NSFileHandle *)connection
{
    // Parse the request
    NSString *requestString = [[[NSString alloc] initWithData:requestData encoding:NSASCIIStringEncoding] autorelease];
    NSLog(@"GSWTaskD: -processRequestData: request string: %@", requestString);
    NSArray *lines = [requestString componentsSeparatedByString:@"\r\n"];
    if ([lines count] > 0) {
        NSString *requestLine = [lines objectAtIndex:0];
        NSLog(@"GSWTaskD: -processRequestData: request line: %@", requestLine);
        NSArray *components = [requestLine componentsSeparatedByString:@" "];
        if ([components count] >= 2) {
            NSString *method = [components objectAtIndex:0];
            NSString *path = [components objectAtIndex:1];
            NSLog(@"GSWTaskD: -processRequestData: method: %@", method);
            NSLog(@"GSWTaskD: -processRequestData: path: %@", path);
            
            // Check if this is a REST API request or WOMP protocol request
            if ([path hasPrefix:@"/list"] || [path hasPrefix:@"/details/"] || 
                [path hasPrefix:@"/launch/"] || [path hasPrefix:@"/terminate/"] || 
                [path hasPrefix:@"/restart/"] || [path hasPrefix:@"/kill/"]) {
                
                GSWTaskdRESTHandler *restHandler = 
                    [[[GSWTaskdRESTHandler alloc] initWithConnection:connection monitor:_monitor] autorelease];
                [restHandler handleRESTRequest:path];
                
            } else {
                
                GSWTaskdWOMPHandler *wompHandler = 
                    [[[GSWTaskdWOMPHandler alloc] initWithConnection:connection monitor:_monitor] autorelease];
                [wompHandler handleWOMPRequest:path];
            }
        } else {
            [self sendError:HTTP_BAD_REQUEST message:@"Bad Request" toConnection:connection];
        }
    } else {
        [self sendError:HTTP_BAD_REQUEST message:@"Bad Request" toConnection:connection];
    }
}

- (void)sendError:(int)statusCode message:(NSString *)message toConnection:(NSFileHandle *)connection
{
    NSString *statusMessage;
    switch (statusCode) {
        case HTTP_REQUEST_TIMEOUT:
            statusMessage = @"Request Timeout";
            break;
        case HTTP_REQUEST_ENTITY_TOO_LARGE:
            statusMessage = @"Request Entity Too Large";
            break;
        default:
            statusMessage = @"Internal Server Error";
            break;
    }

    NSString *response = [NSString stringWithFormat:@"HTTP/1.1 %d %@\r\n",
                                                     statusCode, statusMessage];
    response = [response stringByAppendingFormat:@"Content-Type: text/plain\r\n"];
    response = [response stringByAppendingFormat:@"Content-Length: %lu\r\n",
                 (unsigned long)[message length]];
    response = [response stringByAppendingFormat:@"Connection: close\r\n"];
    response = [response stringByAppendingFormat:@"\r\n"];
    response = [response stringByAppendingFormat:@"%@", message];

    NSData *responseData = [response dataUsingEncoding:NSASCIIStringEncoding];
    [connection writeData:responseData];
}

- (void)logError:(NSString *)error
{
    NSLog(@"ERROR: %@", error);
}

- (void)logMessage:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format locale:nil arguments:args];
    va_end(args);
    
    NSLog(@"GSWTaskD: %@", message);
    
    [message release];
}

- (void) dealloc
{
    [_selfLock release];
    [_listeningThreads release];
    [_siteConfig release];
    [_siteConfigPath release];
    [_connections release];
    [_monitor release];
    [super dealloc];
}

@end