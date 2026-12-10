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
#import "AppInstance.h"

@implementation GSWLocalMonitor

- (id)init
{
    self = [super init];
    if (self) {
        _instances = [[NSMutableArray alloc] init];
        _instancesLock = [[NSLock alloc] init];
        
        // Default log directory
        NSString *libraryPath = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES)[0];
        _logDirectory = [libraryPath stringByAppendingPathComponent:@"Logs/GSWTaskD"];
        
        _statisticsInterval = 60; // Default 60 seconds
    }
    return self;
}

- (void)setLogDirectory:(NSString *)path
{
    [_instancesLock lock];
    ASSIGN(_logDirectory, path);
    [_instancesLock unlock];
}

- (NSString *)logDirectory
{
    [_instancesLock lock];
    NSString *result = [_logDirectory copy];
    [_instancesLock unlock];
    return [result autorelease];
}

- (BOOL)startInstance:(NSString *)appName
               atPath:(NSString *)appPath
              withPort:(int)port
     andAdditionalArgs:(NSArray *)additionalArgs
{
    [_instancesLock lock];
    
    // Check if instance is already running
    for (AppInstance *instance in _instances) {
        if ([[instance appName] isEqualToString:appName]) {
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
    
    // Create instance record
    AppInstance *instance = [[[AppInstance alloc] initWithName:appName atPath:appPath] autorelease];
    [instance setPort:port];
    
    [_instances addObject:instance];
    
    [_instancesLock unlock];
    
    [self logMessage:@"New instance started: %@", appName];
    
    return YES;
}

- (BOOL)stopInstance:(NSString *)appName
{
    [_instancesLock lock];
    
    BOOL found = NO;
    NSUInteger index = 0;
    
    for (AppInstance *instance in _instances) {
        if ([[instance appName] isEqualToString:appName]) {
            NSTask *task = [instance task];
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
    
    for (AppInstance *instance in _instances) {
        if ([[instance appName] isEqualToString:appName]) {
            NSTask *task = [instance task];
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
    
    for (AppInstance *instance in _instances) {
        if ([[instance appName] isEqualToString:appName]) {
            NSString *appPath = [instance appPath];
            int port = [[instance port] intValue];
            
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

- (void)updateInstance:(NSString *)appName
                  host:(NSString *)host
                  port:(NSString *)port
                 state:(NSString *)state
{
    [_instancesLock lock];
    
    // Find existing instance or create new one
    AppInstance *instance = nil;
    for (AppInstance *inst in _instances) {
        if ([[inst appName] isEqualToString:appName]) {
            instance = inst;
            break;
        }
    }
    
    if (instance == nil) {
        instance = [[[AppInstance alloc] initWithName:appName atPath:host] autorelease];
        [instance setPort:[port intValue]];
        [_instances addObject:instance];
    }
    
    [_instancesLock unlock];
}

- (AppInstance *)instanceForName:(NSString *)appName port:(NSString *)port
{
    [_instancesLock lock];
    
    AppInstance *result = nil;
    for (AppInstance *instance in _instances) {
        if ([[instance appName] isEqualToString:appName] && 
            [instance port] == [port intValue]) {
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

- (void)startStatisticsPolling
{
    [_instancesLock lock];
    
    if (_statisticsTimer) {
        [_statisticsTimer invalidate];
        RELEASE(_statisticsTimer);
        _statisticsTimer = nil;
    }
    
    _statisticsTimer = [[NSTimer scheduledTimerWithTimeInterval:_statisticsInterval
                                                         target:self
                                                       selector:@selector(pollStatistics:)
                                                       userInfo:nil
                                                        repeats:YES] retain];
    
    [_instancesLock unlock];
}

- (void)stopStatisticsPolling
{
    [_instancesLock lock];
    
    if (_statisticsTimer) {
        [_statisticsTimer invalidate];
        RELEASE(_statisticsTimer);
        _statisticsTimer = nil;
    }
    
    [_instancesLock unlock];
}

- (void)pollStatistics:(NSTimer *)timer
{
    NSArray *instances = [self allInstances];
    
    for (AppInstance *instance in instances) {
        [self pollInstanceStatistics:instance];
    }
}

- (void)pollInstanceStatistics:(AppInstance *)instance
{
    // For now, just update the timestamp
    [instance setStatisticsTimestamp:[NSDate date]];
}

- (NSString *)logFileForInstance:(AppInstance *)instance
{
    NSString *appName = [instance appName];
    NSString *port = [NSString stringWithFormat:@"%d", [instance port]];
    
    NSString *logFileName = [NSString stringWithFormat:@"%@_%@.log", appName, port];
    NSString *logsDirectory = [self logDirectory];
    
    NSString *logFilePath = [logsDirectory stringByAppendingPathComponent:logFileName];
    
    return logFilePath;
}

- (void)redirectOutputToLog:(AppInstance *)instance
{
    NSString *logFile = [self logFileForInstance:instance];
    NSFileHandle *logHandle = [NSFileHandle fileHandleForWritingAtPath:logFile];
    if (logHandle) {
        // Redirect instance output to log file
        // This would be done when the instance is created
        [logHandle closeFile];
    }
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
    RELEASE(_logDirectory);
    [_statisticsTimer invalidate];
    RELEASE(_statisticsTimer);
    [super dealloc];
}

@end