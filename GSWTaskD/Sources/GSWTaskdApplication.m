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
    [timeout invalidate]; 
    [timeout release]; 
    [super dealloc]; 
}
@end

@implementation GSWTaskdApplication

static const int defaultPort = 1085;
static const unsigned long maxRequestSize = 1048576; // 1 MB

- (id)init
{
    self = [super init];
    if (self) {
        _selfLock = [[NSLock alloc] init];
        _listeningThreads = [[NSMutableArray alloc] init];
        _siteConfig = [[NSMutableDictionary alloc] init];
        _connections = [[NSMutableDictionary alloc] init];
        _runningInstances = [[NSMutableArray alloc] init];
        _isRunning = NO;
        
        // Default site configuration path
        ASSIGN(_siteConfigPath, @"~/.GNUstep/GSWebTaskd/siteConfig.plist");
    }
    return self;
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
        [self finishConnection:conn];
        return;
    }
    [conn->buffer appendData:chunk];
    
    if ([conn->buffer length] > maxRequestSize) {
        [self sendError:413 message:@"Request Entity Too Large" toConnection:fh];
        [self finishConnection:conn];
        return;
    }
    
    // Have we received the full header block?
    NSData *terminator = [@"\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    if ([conn->buffer rangeOfData:terminator options:0
                            range:NSMakeRange(0, [conn->buffer length])].location != NSNotFound) {
        [self processRequestData:conn->buffer onConnection:fh];
        [self finishConnection:conn];
    } else {
        [fh readInBackgroundAndNotify];   // keep reading
    }
}

- (void)connectionTimedOut:(NSTimer *)timer
{
    GSWTaskdConnection *conn = [timer userInfo];
    [self sendError:408 message:@"Request Timeout" toConnection:conn->handle];
    [self finishConnection:conn];
}

- (void)finishConnection:(GSWTaskdConnection *)conn
{
    [conn->timeout invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self
        name:NSFileHandleReadCompletionNotification object:conn->handle];
    [conn->handle closeFile];
    [_connections removeObjectForKey:[NSValue valueWithNonretainedObject:conn->handle]];
}

- (void)processRequestData:(NSData *)requestData onConnection:(NSFileHandle *)connection
{
    // Parse the request
    NSString *requestString = [[NSString alloc] initWithData:requestData encoding:NSASCIIStringEncoding];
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
            
            // Parse the WOMP protocol URL
            // Format: /gswtaskd.gswa/lb?applicationName=<name>&applicationHost=<host>&applicationPort=<port>&message=<type>
            NSString *response = [self handleWOMPRequest:path];
            NSLog(@"GSWTaskD: -processRequestData: response: %@", response);
            
            NSData *responseData = [response dataUsingEncoding:NSASCIIStringEncoding];
            [connection writeData:responseData];
        } else {
            [self sendError:400 message:@"Bad Request" toConnection:connection];
        }
    } else {
        [self sendError:400 message:@"Bad Request" toConnection:connection];
    }
}

- (NSString *)handleWOMPRequest:(NSString *)path
{
    NSLog(@"GSWTaskD: -handleWOMPRequest: path: %@", path);
    
    // Check if this is a REST API request or WOMP protocol request
    if ([path hasPrefix:@"/list"] || [path hasPrefix:@"/details/"] || 
        [path hasPrefix:@"/launch/"] || [path hasPrefix:@"/terminate/"] || 
        [path hasPrefix:@"/restart/"] || [path hasPrefix:@"/kill/"]) {
        return [self handleRESTRequest:path];
    }
    
    // Parse the WOMP protocol path
    // Expected format: /gswtaskd.gswa/lb/applicationName=<name>&applicationHost=<host>&applicationPort=<port>&message=<type>
    // Or: /gswtaskd.woa/lb/applicationName=<name>&applicationHost=<host>&applicationPort=<port>&message=<type>
    
    // Find /lb/ in the path and extract everything after it as parameters
    NSRange lbRange = [path rangeOfString:@"/lb/"];
    if (lbRange.location == NSNotFound) {
        return [self generateErrorResponse:@"Invalid WOMP request: missing /lb/"];
    }
    
    // Extract the parameters after /lb/
    NSString *parameterString = [path substringFromIndex:lbRange.location + 4]; // Skip "/lb/"
    NSLog(@"GSWTaskD: -handleWOMPRequest: parameterString: %@", parameterString);
    
    // Parse parameters
    NSMutableDictionary *params = [NSMutableDictionary dictionary];
    NSArray *paramComponents = [parameterString componentsSeparatedByString:@"&"];
    NSLog(@"GSWTaskD: -handleWOMPRequest: paramComponents: %@", paramComponents);
    
    for (NSString *param in paramComponents) {
        NSArray *keyValue = [param componentsSeparatedByString:@"="];
        if ([keyValue count] == 2) {
            NSString *key = [keyValue objectAtIndex:0];
            NSString *value = [keyValue objectAtIndex:1];
            value = [value stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
            params[key] = value;
            NSLog(@"GSWTaskD: -handleWOMPRequest: parsed param: %@=%@", key, value);
        }
    }
    
    // Get the WOMP command
    NSString *command = [params objectForKey:@"message"];
    NSLog(@"GSWTaskD: -handleWOMPRequest: command: %@", command);
    
    if (!command || [command length] == 0) {
        return [self generateErrorResponse:@"Missing message parameter"];
    }
    
    // Handle different WOMP commands
    if ([command isEqualToString:@"hasStarted"]) {
        return [self handleHasStartedCommand:params];
    } else if ([command isEqualToString:@"lifebeat"]) {
        return [self handleLifebeatCommand:params];
    } else if ([command isEqualToString:@"willStop"]) {
        return [self handleWillStopCommand:params];
    } else if ([command isEqualToString:@"willCrash"]) {
        return [self handleWillCrashCommand:params];
    } else {
        return [self generateErrorResponse:[NSString stringWithFormat:@"Unknown command: %@", command]];
    }
}

- (NSString *)handleRESTRequest:(NSString *)path
{
    NSLog(@"GSWTaskD: -handleRESTRequest: path: %@", path);
    
    // Parse the REST API path
    NSArray *pathComponents = [path componentsSeparatedByString:@"/"];
    if ([pathComponents count] < 2) {
        return [self generateErrorResponse:@"Invalid REST API path"];
    }
    
    NSString *command = [pathComponents objectAtIndex:1];
    
    if ([command isEqualToString:@"list"]) {
        return [self handleListCommand:pathComponents];
    } else if ([command isEqualToString:@"details"]) {
        return [self handleDetailsCommand:pathComponents];
    } else if ([command isEqualToString:@"launch"]) {
        return [self handleLaunchCommand:pathComponents];
    } else if ([command isEqualToString:@"terminate"]) {
        return [self handleTerminateCommand:pathComponents];
    } else if ([command isEqualToString:@"restart"]) {
        return [self handleRestartCommand:pathComponents];
    } else if ([command isEqualToString:@"kill"]) {
        return [self handleKillCommand:pathComponents];
    } else {
        return [self generateErrorResponse:[NSString stringWithFormat:@"Unknown command: %@", command]];
    }
}

- (NSString *)handleListCommand:(NSArray *)pathComponents
{
    NSLog(@"GSWTaskD: -handleListCommand:");
    
    NSMutableString *responseBody = [NSMutableString string];
    [responseBody appendString:@"GSWTaskD Instance List\r\n"];
    [responseBody appendString:@"=====================\r\n"];
    
    [_selfLock lock];
    for (NSDictionary *instance in _runningInstances) {
        NSString *appName = [instance objectForKey:@"appName"];
        NSString *appPort = [instance objectForKey:@"appPort"];
        NSString *state = [instance objectForKey:@"state"];
        NSString *lastActivity = [instance objectForKey:@"lastActivity"];
        NSString *pid = [instance objectForKey:@"pid"];
        
        [responseBody appendFormat:@"%@ (PID: %@)\r\n", appName, pid];
        [responseBody appendFormat:@"  Port: %@\r\n", appPort];
        [responseBody appendFormat:@"  State: %@\r\n", state];
        [responseBody appendFormat:@"  Last Activity: %@\r\n", lastActivity];
        [responseBody appendFormat:@"\r\n"];
    }
    [_selfLock unlock];
    
    if ([_runningInstances count] == 0) {
        [responseBody appendString:@"No instances running\r\n"];
    }
    
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleDetailsCommand:(NSArray *)pathComponents
{
    NSLog(@"GSWTaskD: -handleDetailsCommand: %@", pathComponents);
    
    if ([pathComponents count] < 3) {
        NSString *responseBody = @"GSWTaskD: Missing application name or port\r\n";
        return [self generateHTTPResponse:400 message:responseBody];
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    [_selfLock lock];
    NSDictionary *instance = nil;
    for (NSDictionary *inst in _runningInstances) {
        if ([[inst objectForKey:@"appName"] isEqualToString:appName] && 
            [[inst objectForKey:@"appPort"] isEqualToString:port]) {
            instance = inst;
            break;
        }
    }
    [_selfLock unlock];
    
    if (instance == nil) {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: No instance found for %@:%@\r\n", appName, port];
        return [self generateHTTPResponse:404 message:responseBody];
    }
    
    NSMutableString *responseBody = [NSMutableString string];
    [responseBody appendFormat:@"Details for %@ (PID: %@)\r\n", [instance objectForKey:@"appName"], [instance objectForKey:@"pid"]];
    [responseBody appendFormat:@"=================\r\n"];
    [responseBody appendFormat:@"Port: %@\r\n", [instance objectForKey:@"appPort"]];
    [responseBody appendFormat:@"State: %@\r\n", [instance objectForKey:@"state"]];
    [responseBody appendFormat:@"Last Activity: %@\r\n", [instance objectForKey:@"lastActivity"]];
    [responseBody appendFormat:@"Command path: %@\r\n", [instance objectForKey:@"commandPath"]];
    
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleLaunchCommand:(NSArray *)pathComponents
{
    NSLog(@"GSWTaskD: -handleLaunchCommand: %@", pathComponents);
    
    // Implement launch command
    NSString *responseBody = @"GSWTaskD: Launch command - implementation needed\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleTerminateCommand:(NSArray *)pathComponents
{
    NSLog(@"GSWTaskD: -handleTerminateCommand: %@", pathComponents);
    
    // Implement terminate command
    NSString *responseBody = @"GSWTaskD: Terminate command - implementation needed\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleRestartCommand:(NSArray *)pathComponents
{
    NSLog(@"GSWTaskD: -handleRestartCommand: %@", pathComponents);
    
    // Implement restart command
    NSString *responseBody = @"GSWTaskD: Restart command - implementation needed\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleKillCommand:(NSArray *)pathComponents
{
    NSLog(@"GSWTaskD: -handleKillCommand: %@", pathComponents);
    
    // Implement kill command
    NSString *responseBody = @"GSWTaskD: Kill command - implementation needed\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (void)updateInstance:(NSString *)appName host:(NSString *)host port:(NSString *)port state:(NSString *)state
{
    [_selfLock lock];
    
    // Find existing instance or create new one
    NSMutableDictionary *instance = nil;
    for (NSMutableDictionary *inst in _runningInstances) {
        if ([[inst objectForKey:@"appName"] isEqualToString:appName] && 
            [[inst objectForKey:@"appPort"] isEqualToString:port]) {
            instance = inst;
            break;
        }
    }
    
    if (instance == nil) {
        instance = [NSMutableDictionary dictionary];
        [instance setObject:appName forKey:@"appName"];
        [instance setObject:host forKey:@"appHost"];
        [instance setObject:port forKey:@"appPort"];
        [_runningInstances addObject:instance];
    }
    
    [instance setObject:state forKey:@"state"];
    [instance setObject:[NSDate date] forKey:@"lastActivity"];
    
    [_selfLock unlock];
}

- (NSString *)handleHasStartedCommand:(NSDictionary *)params
{
    NSString *appHost = [params objectForKey:@"applicationHost"];
    NSString *appPort = [params objectForKey:@"applicationPort"];
    NSString *appName = [params objectForKey:@"applicationName"];
    
    NSLog(@"WOMP: Instance has started - %@:%@", appHost, appPort);
    
    // Update instance tracking
    [self updateInstance:appName host:appHost port:appPort state:@"started"];
    
    NSString *responseBody = @"GSWTaskD: Instance started\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleLifebeatCommand:(NSDictionary *)params
{
    NSString *appHost = [params objectForKey:@"applicationHost"];
    NSString *appPort = [params objectForKey:@"applicationPort"];
    NSString *appName = [params objectForKey:@"applicationName"];
    
    NSLog(@"WOMP: Lifebeat from %@:%@", appHost, appPort);
    
    // Update instance tracking
    [self updateInstance:appName host:appHost port:appPort state:@"running"];
    
    NSString *responseBody = @"GSWTaskD: Lifebeat received\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleWillStopCommand:(NSDictionary *)params
{
    NSString *appHost = [params objectForKey:@"applicationHost"];
    NSString *appPort = [params objectForKey:@"applicationPort"];
    NSString *appName = [params objectForKey:@"applicationName"];
    
    NSLog(@"WOMP: Instance will stop - %@:%@", appHost, appPort);
    
    // Update instance tracking
    [self updateInstance:appName host:appHost port:appPort state:@"stopping"];
    
    NSString *responseBody = @"GSWTaskD: Instance will stop\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)handleWillCrashCommand:(NSDictionary *)params
{
    NSString *appHost = [params objectForKey:@"applicationHost"];
    NSString *appPort = [params objectForKey:@"applicationPort"];
    NSString *appName = [params objectForKey:@"applicationName"];
    
    NSLog(@"WOMP: Instance will crash - %@:%@", appHost, appPort);
    
    // Update instance tracking
    [self updateInstance:appName host:appHost port:appPort state:@"crashing"];
    
    NSString *responseBody = @"GSWTaskD: Instance will crash\r\n";
    return [self generateHTTPResponse:200 message:responseBody];
}

- (NSString *)generateHTTPResponse:(int)statusCode message:(NSString *)message
{
    NSString *response = [NSString stringWithFormat:@"HTTP/1.1 %d\r\n", statusCode];
    response = [response stringByAppendingFormat:@"Content-Type: text/plain\r\n"];
    response = [response stringByAppendingFormat:@"Content-Length: %lu\r\n", (unsigned long)[message length]];
    response = [response stringByAppendingFormat:@"Connection: close\r\n"];
    response = [response stringByAppendingFormat:@"\r\n"];
    response = [response stringByAppendingFormat:@"%@", message];
    
    return response;
}

- (NSString *)generateErrorResponse:(NSString *)errorMessage
{
    return [self generateHTTPResponse:400 message:[NSString stringWithFormat:@"Error: %@\n", errorMessage]];
}

- (void)sendError:(int)statusCode message:(NSString *)message toConnection:(NSFileHandle *)connection
{
    NSString *response = [NSString stringWithFormat:@"HTTP/1.1 %d\r\n", statusCode];
    response = [response stringByAppendingFormat:@"Content-Type: text/plain\r\n"];
    response = [response stringByAppendingFormat:@"Content-Length: %lu\r\n", (unsigned long)[message length]];
    response = [response stringByAppendingFormat:@"Connection: close\r\n"];
    response = [response stringByAppendingFormat:@"\r\n"];
    response = [response stringByAppendingFormat:@"%@", message];
    
    NSData *responseData = [response dataUsingEncoding:NSASCIIStringEncoding];
    [connection writeData:responseData];
    [connection closeFile];
}

- (NSDictionary *)parseSiteConfig:(NSString *)configPath
{
    // Implementation for parsing site configuration
    // This would read and parse the plist file
    return nil;
}

- (NSData *)generateResponseForRequest:(NSDictionary *)request
{
    // Implementation for generating HTTP response
    // This would format the response data
    return nil;
}

- (void)logError:(NSString *)error
{
    NSLog(@"ERROR: %@", error);
}

- (void)logMessage:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    
    NSLog(@"GSWeb Task Daemon: %@", message);
    
    [message release];
}

- (void) dealloc
{
    RELEASE(_selfLock);
    RELEASE(_listeningThreads);
    RELEASE(_siteConfig);
    RELEASE(_siteConfigPath);
    RELEASE(_connections);
    RELEASE(_runningInstances);
    [super dealloc];
}

@end
