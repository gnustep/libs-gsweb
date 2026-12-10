/** GSWTaskdRESTHandler.m - <title>GSWTaskD: Class GSWTaskdRESTHandler</title>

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

#import "GSWTaskdRESTHandler.h"
#import "GSWLocalMonitor.h"
#import "AppInstance.h"

@implementation GSWTaskdRESTHandler

- (void)handleRESTRequest:(NSString *)path
{
    [self logMessage:@"Handling REST request: %@", path];
    
    // Parse the REST API path
    NSArray *pathComponents = [path componentsSeparatedByString:@"/"];
    if ([pathComponents count] < 2) {
        [self sendError:400 message:@"Invalid REST API path"];
        return;
    }
    
    NSString *command = [pathComponents objectAtIndex:1];
    
    if ([command isEqualToString:@"list"]) {
        [self handleListCommand];
    } else if ([command isEqualToString:@"details"]) {
        [self handleDetailsCommand:pathComponents];
    } else if ([command isEqualToString:@"launch"]) {
        [self handleLaunchCommand:pathComponents];
    } else if ([command isEqualToString:@"terminate"]) {
        [self handleTerminateCommand:pathComponents];
    } else if ([command isEqualToString:@"restart"]) {
        [self handleRestartCommand:pathComponents];
    } else if ([command isEqualToString:@"kill"]) {
        [self handleKillCommand:pathComponents];
    } else {
        [self sendError:400 message:[NSString stringWithFormat:@"Unknown command: %@", command]];
    }
}

- (void)handleListCommand
{
    [self logMessage:@"Handling list command"];
    
    NSMutableString *responseBody = [NSMutableString string];
    [responseBody appendString:@"GSWTaskD Instance List\r\n"];
    [responseBody appendString:@"=====================\r\n"];
    
    NSArray *instances = [_monitor allInstances];
    
    if ([instances count] == 0) {
        [responseBody appendString:@"No instances running\r\n"];
    } else {
        for (AppInstance *instance in instances) {
            [responseBody appendFormat:@"%@ (PID: %ld)\r\n", [instance appName], (long)[instance instanceID]];
            [responseBody appendFormat:@"  Port: %d\r\n", [instance port]];
            [responseBody appendFormat:@"  State: %@\r\n", [instance state]];
            [responseBody appendFormat:@"  Last Activity: %@\r\n", [instance lastActivity]];
            [responseBody appendFormat:@"\r\n"];
        }
    }
    
    [self sendResponse:responseBody];
}

- (void)handleDetailsCommand:(NSArray *)pathComponents
{
    [self logMessage:@"Handling details command"];
    
    if ([pathComponents count] < 3) {
        [self sendError:400 message:@"Missing application name or port"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    AppInstance *instance = [_monitor instanceForName:appName port:port];
    
    if (!instance) {
        [self sendError:404 message:[NSString stringWithFormat:@"No instance found for %@:%@", appName, port]];
        return;
    }
    
    NSMutableString *responseBody = [NSMutableString string];
    [responseBody appendFormat:@"Details for %@ (PID: %ld)\r\n", [instance appName], (long)[instance instanceID]];
    [responseBody appendFormat:@"=================\r\n"];
    [responseBody appendFormat:@"Port: %d\r\n", [instance port]];
    [responseBody appendFormat:@"State: %@\r\n", [instance state]];
    [responseBody appendFormat:@"Last Activity: %@\r\n", [instance lastActivity]];
    [responseBody appendFormat:@"Command path: %@\r\n", [instance commandPath]];
    
    [self sendResponse:responseBody];
}

- (void)handleLaunchCommand:(NSArray *)pathComponents
{
    [self logMessage:@"Handling launch command"];
    
    if ([pathComponents count] < 4) {
        [self sendError:400 message:@"Missing application name or port"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    BOOL success = [_monitor startInstance:appName atPath:appName withPort:[port intValue] andAdditionalArgs:nil];
    
    if (success) {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Started %@ on port %@\r\n", appName, port];
        [self sendResponse:responseBody];
    } else {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Failed to start %@ on port %@\r\n", appName, port];
        [self sendError:500 message:responseBody];
    }
}

- (void)handleTerminateCommand:(NSArray *)pathComponents
{
    [self logMessage:@"Handling terminate command"];
    
    if ([pathComponents count] < 3) {
        [self sendError:400 message:@"Missing application name or port"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    BOOL success = [_monitor stopInstance:appName];
    
    if (success) {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Terminated %@ on port %@\r\n", appName, port];
        [self sendResponse:responseBody];
    } else {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Failed to terminate %@ on port %@\r\n", appName, port];
        [self sendError:500 message:responseBody];
    }
}

- (void)handleRestartCommand:(NSArray *)pathComponents
{
    [self logMessage:@"Handling restart command"];
    
    if ([pathComponents count] < 4) {
        [self sendError:400 message:@"Missing application name or port"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    BOOL success = [_monitor restartInstance:appName];
    
    if (success) {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Restarted %@ on port %@\r\n", appName, port];
        [self sendResponse:responseBody];
    } else {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Failed to restart %@ on port %@\r\n", appName, port];
        [self sendError:500 message:responseBody];
    }
}

- (void)handleKillCommand:(NSArray *)pathComponents
{
    [self logMessage:@"Handling kill command"];
    
    if ([pathComponents count] < 3) {
        [self sendError:400 message:@"Missing application name or port"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    BOOL success = [_monitor killInstance:appName];
    
    if (success) {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Killed %@ on port %@\r\n", appName, port];
        [self sendResponse:responseBody];
    } else {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Failed to kill %@ on port %@\r\n", appName, port];
        [self sendError:500 message:responseBody];
    }
}

@end