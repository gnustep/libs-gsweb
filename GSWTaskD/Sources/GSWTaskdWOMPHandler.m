/** GSWTaskdWOMPHandler.m - <title>GSWTaskD: Class GSWTaskdWOMPHandler</title>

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

#import "GSWTaskdWOMPHandler.h"
#import "GSWLocalMonitor.h"

@implementation GSWTaskdWOMPHandler

- (void)handleWOMPRequest:(NSString *)path
{
    [self logMessage:@"Handling WOMP request: %@", path];
    
    // Find /lb/ in the path and extract everything after it as parameters
    NSRange lbRange = [path rangeOfString:@"/lb/"];
    if (lbRange.location == NSNotFound) {
        [self sendError:400 message:@"Invalid WOMP request: missing /lb/"];
        return;
    }
    
    // Extract the parameters after /lb/
    NSString *parameterString = [path substringFromIndex:lbRange.location + 4]; // Skip "/lb/"
    [self logMessage:@"Parameter string: %@", parameterString];
    
    // Parse parameters
    [self parseQueryString:parameterString];
    
    // Get the WOMP command
    NSString *command = [_params objectForKey:@"message"];
    [self logMessage:@"Command: %@", command];
    
    if (!command || [command length] == 0) {
        [self sendError:400 message:@"Missing message parameter"];
        return;
    }
    
    // Handle different WOMP commands
    if ([command isEqualToString:@"hasStarted"]) {
        [self handleHasStartedCommand];
    } else if ([command isEqualToString:@"lifebeat"]) {
        [self handleLifebeatCommand];
    } else if ([command isEqualToString:@"willStop"]) {
        [self handleWillStopCommand];
    } else if ([command isEqualToString:@"willCrash"]) {
        [self handleWillCrashCommand];
    } else {
        [self sendError:400 message:[NSString stringWithFormat:@"Unknown command: %@", command]];
    }
}

- (NSString *)appNameFromParams
{
    return [_params objectForKey:@"applicationName"];
}

- (NSString *)appHostFromParams
{
    return [_params objectForKey:@"applicationHost"];
}

- (NSString *)appPortFromParams
{
    return [_params objectForKey:@"applicationPort"];
}

- (void)handleHasStartedCommand
{
    NSString *appHost = [self appHostFromParams];
    NSString *appPort = [self appPortFromParams];
    NSString *appName = [self appNameFromParams];
    
    [self logMessage:@"Instance has started - %@:%@", appHost, appPort];
    
    // Update instance tracking
    [_monitor updateInstance:appName host:appHost port:appPort state:@"started"];
    
    NSString *responseBody = @"GSWTaskD: Instance started\r\n";
    [self sendResponse:responseBody];
}

- (void)handleLifebeatCommand
{
    NSString *appHost = [self appHostFromParams];
    NSString *appPort = [self appPortFromParams];
    NSString *appName = [self appNameFromParams];
    
    [self logMessage:@"Lifebeat from %@:%@", appHost, appPort];
    
    // Update instance tracking
    [_monitor updateInstance:appName host:appHost port:appPort state:@"running"];
    
    NSString *responseBody = @"GSWTaskD: Lifebeat received\r\n";
    [self sendResponse:responseBody];
}

- (void)handleWillStopCommand
{
    NSString *appHost = [self appHostFromParams];
    NSString *appPort = [self appPortFromParams];
    NSString *appName = [self appNameFromParams];
    
    [self logMessage:@"Instance will stop - %@:%@", appHost, appPort];
    
    // Update instance tracking
    [_monitor updateInstance:appName host:appHost port:appPort state:@"stopping"];
    
    NSString *responseBody = @"GSWTaskD: Instance will stop\r\n";
    [self sendResponse:responseBody];
}

- (void)handleWillCrashCommand
{
    NSString *appHost = [self appHostFromParams];
    NSString *appPort = [self appPortFromParams];
    NSString *appName = [self appNameFromParams];
    
    [self logMessage:@"Instance will crash - %@:%@", appHost, appPort];
    
    // Update instance tracking
    [_monitor updateInstance:appName host:appHost port:appPort state:@"crashing"];
    
    NSString *responseBody = @"GSWTaskD: Instance will crash\r\n";
    [self sendResponse:responseBody];
}

@end