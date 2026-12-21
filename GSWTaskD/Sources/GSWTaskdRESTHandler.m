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
#import "HTTPStatusCodes.h"

@implementation GSWTaskdRESTHandler

- (void)handleRESTRequest:(NSString *)path
{
    [self logMessage:[NSString stringWithFormat:@"Handling REST request: %@", path]];
    
    // Parse the REST API path
    NSArray *pathComponents = [path componentsSeparatedByString:@"/"];
    if ([pathComponents count] < 2) {
        [self sendError:HTTP_BAD_REQUEST message:@"Invalid REST API path"];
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
        [self sendError:HTTP_NOT_IMPLEMENTED
                                message:[NSString stringWithFormat:@"Unsupported: %@", command]];
    }
}

- (void)handleListCommand
{
    [self logMessage:[NSString stringWithFormat:@"Handling list command"]];
    
    NSArray *instances = [_monitor allInstances];
    NSMutableArray *instancesArray = [NSMutableArray array];
    
    for (AppInstance *instance in instances) {
        NSMutableDictionary *instanceDict = [NSMutableDictionary dictionary];
        
        NSString *appName = [instance appName];
        NSString *appPath = [instance appPath];
        int port = [instance port];
        
        NSLog(@"GSWTaskD: Processing instance: appName='%@' appPath='%@' port=%d", appName, appPath, port);
        
        if (appName != nil) {
            [instanceDict setObject:appName forKey:@"appName"];
        }
        
        if (appPath != nil) {
            [instanceDict setObject:appPath forKey:@"appPath"];
        }
        
        NSString *portStr = [NSString stringWithFormat:@"%d", port];
        [instanceDict setObject:portStr forKey:@"port"];
        
        NSString *state = [instance state];
        if (state != nil) {
            [instanceDict setObject:state forKey:@"state"];
        }
        
        NSDate *lastActivity = [instance lastActivity];
        if (lastActivity != nil) {
            // Convert NSDate to ISO8601 string (GMT/Z timezone) for JSON serialization
            NSDateFormatter *dateFormat = [[NSDateFormatter alloc] init];
            [dateFormat setTimeZone:[NSTimeZone timeZoneWithName:@"GMT"]];
            [dateFormat setDateFormat:@"yyyy'-'MM'-'dd'T'HH':'mm':'ss'Z'"];
            NSString *lastActivityStr = [dateFormat stringFromDate:lastActivity];
            [dateFormat release];
            [instanceDict setObject:lastActivityStr forKey:@"lastActivity"];
        }
        
        if ([instance statistics] != nil) {
            // Convert statistics dictionary to JSON-compatible format
            NSMutableDictionary *statsDict = [NSMutableDictionary dictionary];
            NSDictionary *stats = [instance statistics];
            for (NSString *key in [stats keyEnumerator]) {
                id value = [stats objectForKey:key];
                if ([value isKindOfClass:[NSString class]] || 
                    [value isKindOfClass:[NSNumber class]] || 
                    [value isKindOfClass:[NSNull class]]) {
                    [statsDict setObject:value forKey:key];
                } else {
                    [statsDict setObject:[value description] forKey:key];
                }
            }
            [instanceDict setObject:statsDict forKey:@"statistics"];
        }
        
        [instancesArray addObject:instanceDict];
    }
    
    NSDictionary *responseDict = [NSDictionary dictionary];
    
    if ([instancesArray count] == 0) {
        responseDict = [NSDictionary dictionary];
    } else {
        responseDict = [NSDictionary dictionaryWithObject:instancesArray forKey:@"instances"];
    }
    
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:responseDict options:0 error:nil];
    NSString *jsonString = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
    
    [self sendResponse:jsonString];
}

- (void)handleDetailsCommand:(NSArray *)pathComponents
{
    [self logMessage:[NSString stringWithFormat:@"Handling details command"]];
    
    if ([pathComponents count] < 3) {
        [self sendError:HTTP_BAD_REQUEST message:@"Missing application name or port"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    // For now, we look up by appName, but the unique identifier is host:port
    // This is a temporary workaround until we update the REST API to use host:port
    AppInstance *instance = nil;
    for (AppInstance *inst in [_monitor allInstances]) {
        if ([[inst appName] isEqualToString:appName] && 
            [inst port] == [port intValue]) {
            instance = inst;
            break;
        }
    }
    
    if (!instance) {
        [self sendError:HTTP_NOT_FOUND message:[NSString stringWithFormat:@"No instance found for %@:%@", appName, port]];
        return;
    }
    
    NSMutableDictionary *instanceDict = [NSMutableDictionary dictionary];
    
    NSString *instanceAppName = [instance appName];
    if (instanceAppName != nil) {
        [instanceDict setObject:instanceAppName forKey:@"appName"];
    }
    
    NSString *instanceAppPath = [instance appPath];
    if (instanceAppPath != nil) {
        [instanceDict setObject:instanceAppPath forKey:@"appPath"];
    }
    
    NSString *instancePort = [NSString stringWithFormat:@"%d", [instance port]];
    [instanceDict setObject:instancePort forKey:@"port"];
    
    NSString *instanceState = [instance state];
    if (instanceState != nil) {
        [instanceDict setObject:instanceState forKey:@"state"];
    }
    
    NSDate *lastActivity = [instance lastActivity];
    if (lastActivity != nil) {
        // Convert NSDate to ISO8601 string (GMT/Z timezone) for JSON serialization
        NSDateFormatter *dateFormat = [[NSDateFormatter alloc] init];
        [dateFormat setTimeZone:[NSTimeZone timeZoneWithName:@"GMT"]];
        [dateFormat setDateFormat:@"yyyy'-'MM'-'dd'T'HH':'mm':'ss'Z'"];
        NSString *lastActivityStr = [dateFormat stringFromDate:lastActivity];
        [dateFormat release];
        [instanceDict setObject:lastActivityStr forKey:@"lastActivity"];
    }
    
    if ([instance statistics] != nil) {
        [instanceDict setObject:[instance statistics] forKey:@"statistics"];
    }
    
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:instanceDict options:0 error:nil];
    NSString *jsonString = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
    
    [self sendResponse:jsonString];
}

- (void)handleLaunchCommand:(NSArray *)pathComponents
{
    // HTTP Status Code Logic for Launch:
    // - 202 Accepted: Instance is already running (don't restart it)
    // - 200 OK: Instance was successfully started
    // - 500 Internal Server Error: Instance failed to start (general startup failure)
    //
    // Note: 504 Gateway Timeout is NOT used for launch because it indicates
    // an instance failure, not a communication timeout with an external app.
    
    [self logMessage:[NSString stringWithFormat:@"Handling launch command"]];
    
    if ([pathComponents count] < 4) {
        [self sendError:HTTP_BAD_REQUEST message:@"Missing application name or port"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];
    
    // Check if instance is already running
    // For now, we look up by appName, but the unique identifier is host:port
    AppInstance *instance = nil;
    for (AppInstance *inst in [_monitor allInstances]) {
        if ([[inst appName] isEqualToString:appName] && 
            [inst port] == [port intValue]) {
            instance = inst;
            break;
        }
    }
    
    if (instance) {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Instance %@ already running on port %@", appName, port];
        [self sendResponse:responseBody withStatusCode:HTTP_ACCEPTED];
        return;
    }
    
    // Build the full path to the application executable
    // Applications are in: /usr/local/GNUstep/Local/Library/WebApplications/<appName>.gswa/<appName>
    NSString *appDirectory = @"/usr/local/GNUstep/Local/Library/WebApplications";
    NSString *appPath = [NSString stringWithFormat:@"%@/%@.gswa/%@", appDirectory, appName, appName];
    
    // The GSWLocalMonitor already adds -WOPort parameter
    // No additional arguments needed for basic launch
    BOOL success = [_monitor startInstance:appName atPath:appPath withPort:[port intValue] andAdditionalArgs:nil];
    
    if (success) {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Started %@ on port %@\r\n", appName, port];
        [self sendResponse:responseBody];
    } else {
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Failed to start %@ on port %@\r\n", appName, port];
        [self sendError:HTTP_INTERNAL_SERVER_ERROR message:responseBody];
    }
}

- (void)handleTerminateCommand:(NSArray *)pathComponents
{
    // HTTP Status Code Logic for Terminate:
    // - 200 OK: Instance was successfully terminated
    // - 504 Gateway Timeout: Instance didn't respond to terminate request
    // - 500 Internal Server Error: General termination failure
    //
    // Note: 504 is used when the external app doesn't respond, indicating
    // a communication timeout rather than an instance failure.
    
    [self logMessage:@"Handling terminate command"];
    NSLog(@"path is %@", pathComponents !=nil ? pathComponents : @"nil");
    
    if ([pathComponents count] < 3) {
        [self logMessage:@"sendError..."];
        [self sendError:HTTP_BAD_REQUEST message:@"Missing application name or port"];
        [self logMessage:@"sendError done"];
        return;
    }
    
    NSString *appName = [pathComponents objectAtIndex:2];
    NSString *port = [pathComponents objectAtIndex:3];

    NSLog(@"appName: %@",appName);
    NSLog(@"port: %@",port);

    BOOL success = [_monitor stopInstance:appName];
    
    if (success) {
        NSLog(@"GSWTaskD: Terminated %@ on port %@\r\n", appName, port);
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Terminated %@ on port %@\r\n", appName, port];
        NSLog(@"send...");
        [self sendResponse:responseBody];
        NSLog(@"send done");
    } else {
        NSLog(@"send sendErr 1");
        NSString *responseBody = [NSString stringWithFormat:@"GSWTaskD: Failed to terminate %@ on port %@\r\n", appName, port];
        NSLog(@"send sendError...");
        [self sendError:HTTP_GATEWAY_TIMEOUT message:responseBody];
        NSLog(@"send sendError...done");
    }
}

- (void)handleRestartCommand:(NSArray *)pathComponents
{
    // HTTP Status Code Logic for Restart:
    // - 200 OK: Instance was successfully restarted
    // - 504 Gateway Timeout: Instance didn't respond to restart request
    // - 500 Internal Server Error: General restart failure
    //
    // Note: 504 is used when the external app doesn't respond, indicating
    // a communication timeout rather than an instance failure.
    
    [self logMessage:[NSString stringWithFormat:@"Handling restart command"]];
    
    if ([pathComponents count] < 4) {
        [self sendError:HTTP_BAD_REQUEST message:@"Missing application name or port"];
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
        [self sendError:HTTP_GATEWAY_TIMEOUT message:responseBody];
    }
}

- (void)handleKillCommand:(NSArray *)pathComponents
{
    // HTTP Status Code Logic for Kill:
    // - 200 OK: Instance was successfully killed
    // - 504 Gateway Timeout: Instance didn't respond to kill request
    // - 500 Internal Server Error: General kill failure
    //
    // Note: 504 is used when the external app doesn't respond, indicating
    // a communication timeout rather than an instance failure.
    
    [self logMessage:[NSString stringWithFormat:@"Handling kill command"]];
    
    if ([pathComponents count] < 3) {
        [self sendError:HTTP_BAD_REQUEST message:@"Missing application name or port"];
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
        [self sendError:HTTP_GATEWAY_TIMEOUT message:responseBody];
    }
}

@end
