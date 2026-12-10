/** GSWLocalMonitor.m - <title>GSWTaskD: Class GSWLocalMonitor</title>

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

#import "GSWLocalMonitor.h"

@implementation GSWLocalMonitor

- (id)init
{
    self = [super init];
    if (self) {
        _instances = [[NSMutableArray alloc] init];
        _instancesLock = [[NSLock alloc] init];
    }
    return self;
}

- (BOOL)startInstance:(NSString *)appName
               atPath:(NSString *)appPath
              withPort:(int)port
         andAdditionalArgs:(NSArray *)additionalArgs
{
    [_instancesLock lock];
    
    // Check if instance is already running
    for (NSDictionary *instance in _instances) {
        if ([[instance objectForKey:@"name"] isEqualToString:appName]) {
            [_instancesLock unlock];
            [self logError:[NSString stringWithFormat:@"Instance already running: %@", appName]];
            return NO;
        }
    }
    
    // Build command line for GSWeb instance
    NSMutableArray *command = [[NSMutableArray alloc] init];
    [command addObject:appPath];
    [command addObject:@"-WOPort"];
    [command addObject:[NSString stringWithFormat:@"%d", port]];
    [command addObjectsFromArray:additionalArgs];
    
    // Set up environment
    NSMutableDictionary *env = [[NSMutableDictionary alloc] init];
    [env setObject:appName forKey:@"WOApplicationName"];
    [env setObject:[NSString stringWithFormat:@"%d", port] forKey:@"WOPort"];
    
    // Create and launch task
    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:appPath];
    [task setArguments:[command subarrayWithRange:NSMakeRange(1, [command count] - 1)]]; // Remove app path from args
    [task setCurrentDirectoryPath:appPath];
    [task setEnvironment:env];
    
    [task launch];
    
    // Store instance information
    NSMutableDictionary *instanceInfo = [[NSMutableDictionary alloc] init];
    [instanceInfo setObject:appName forKey:@"name"];
    [instanceInfo setObject:appPath forKey:@"path"];
    [instanceInfo setObject:[NSNumber numberWithInt:port] forKey:@"port"];
    [instanceInfo setObject:task forKey:@"task"];
    [instanceInfo setObject:[NSNumber numberWithInt:0] forKey:@"pid"];
    
    [_instances addObject:instanceInfo];
    
    [_instancesLock unlock];
    
    [self logMessage:@"New instance started: %@", appName];
    
    return YES;
}

- (BOOL)stopInstance:(NSString *)appName
{
    [_instancesLock lock];
    
    BOOL found = NO;
    NSUInteger index = 0;
    
    for (NSDictionary *instance in _instances) {
        if ([[instance objectForKey:@"name"] isEqualToString:appName]) {
            NSTask *task = [instance objectForKey:@"task"];
            if (task) {
                [task terminate];
                [task release];
            }
            
            [_instances removeObjectAtIndex:index];
            found = YES;
            [self logMessage:@"Instance stopped: %@", appName];
            break;
        }
        index++;
    }
    
    [_instancesLock unlock];
    return found;
}

- (BOOL)killInstance:(NSString *)appName
{
    [_instancesLock lock];
    
    BOOL found = NO;
    NSUInteger index = 0;
    
    for (NSDictionary *instance in _instances) {
        if ([[instance objectForKey:@"name"] isEqualToString:appName]) {
            NSTask *task = [instance objectForKey:@"task"];
            if (task) {
                [task interrupt];
                [task release];
            }
            
            [_instances removeObjectAtIndex:index];
            found = YES;
            [self logMessage:@"Instance killed: %@", appName];
            break;
        }
        index++;
    }
    
    [_instancesLock unlock];
    return found;
}

- (BOOL)restartInstance:(NSString *)appName
{
    [_instancesLock lock];
    
    for (NSDictionary *instance in _instances) {
        if ([[instance objectForKey:@"name"] isEqualToString:appName]) {
            NSString *appPath = [instance objectForKey:@"path"];
            int port = [[instance objectForKey:@"port"] intValue];
            
            [_instancesLock unlock];
            
            // Remove instance
            [self stopInstance:appName];
            
            // Wait a moment
            [NSThread sleepUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
            
            // Restart
            return [self startInstance:appName atPath:appPath withPort:port andAdditionalArgs:nil];
        }
    }
    
    [_instancesLock unlock];
    return NO;
}

- (NSDictionary *)instanceStatus:(NSString *)appName
{
    [_instancesLock lock];
    
    NSDictionary *result = nil;
    
    for (NSDictionary *instance in _instances) {
        if ([[instance objectForKey:@"name"] isEqualToString:appName]) {
            result = instance;
            break;
        }
    }
    
    [_instancesLock unlock];
    
    return result;
}

- (NSArray *)allInstances
{
    [_instancesLock lock];
    
    NSArray *result = [[_instances copy] autorelease];
    
    [_instancesLock unlock];
    
    return result;
}

- (NSDictionary *)sendCommand:(NSString *)command
                     toInstance:(NSString *)appName
                       withArgs:(NSArray *)args
{
    // Implementation for sending commands to GSWeb instances
    // This would communicate with the instance's administration interface
    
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
    RELEASE(_instances);
    RELEASE(_instancesLock);
    [super dealloc];
}

@end