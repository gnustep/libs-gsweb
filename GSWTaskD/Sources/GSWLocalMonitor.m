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
        _instancesLock = [[NSRecursiveLock alloc] init];
        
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
    // Format: <appPath> -WOHost <bind-address> -WOPort <port>
    NSMutableArray *command = [[NSMutableArray alloc] init];
    [command addObject:appPath];
    [command addObject:@"-WOHost"];
    [command addObject:@"localhost"];  // Default bind address, can be changed later
    [command addObject:@"-WOPort"];
    [command addObject:[NSString stringWithFormat:@"%d", port]];
    [command addObjectsFromArray:additionalArgs];
    
    // Set up environment
    // Start with the current environment and add our specific variables
    NSMutableDictionary *env = [[NSMutableDictionary alloc] init];
    [env addEntriesFromDictionary:[[NSProcessInfo processInfo] environment]];
    [env setObject:appName forKey:@"WOApplicationName"];
    [env setObject:@"localhost" forKey:@"WOHost"];
    [env setObject:[NSString stringWithFormat:@"%d", port] forKey:@"WOPort"];
    
    // Create and launch task
    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:appPath];
    [task setArguments:[command subarrayWithRange:NSMakeRange(1, [command count] - 1)]]; // Remove app path from args
    
    // Set the current directory to the WebApplications directory
    NSString *webApplicationsDir = @"/usr/local/GNUstep/Local/Library/WebApplications";
    [task setCurrentDirectoryPath:webApplicationsDir];
    
    [task setEnvironment:env];
    [env release]; // Release the environment dictionary after setting it on the task
    
    [task launch];
    
    // Create instance record
    AppInstance *instance = [[[AppInstance alloc] initWithName:appName atPath:appPath] autorelease];
    [instance setPort:port];
    
    [_instances addObject:instance];
    
    [_instancesLock unlock];
    
    [self logMessage:[NSString stringWithFormat:@"New instance started: %@", appName]];
    
    return YES;
}

- (BOOL)stopInstance:(NSString *)appName
{
    NSLog(@"GSWLocalMonitor: stopInstance: entering method for %@", appName);
    
    [_instancesLock lock];
    NSLog(@"GSWLocalMonitor: stopInstance: acquired instances lock");
    
    AppInstance *instance = nil;
    for (AppInstance *inst in _instances) {
        if ([[inst appName] isEqualToString:appName]) {
            instance = inst;
            break;
        }
    }
    
    if (!instance) {
        NSLog(@"GSWLocalMonitor: stopInstance: no instance found for %@", appName);
        [_instancesLock unlock];
        NSLog(@"GSWLocalMonitor: stopInstance: released lock, returning NO");
        return NO;
    }
    
    NSLog(@"GSWLocalMonitor: stopInstance: found instance, capturing task and path");
    
    // Retain the instance so it doesn't get deallocated when removed from array
    [instance retain];
    
    // Capture the task and path before removing from registry
    // Must retain them since removing instance from array may deallocate it
    NSTask *task = [[instance task] retain];
    NSString *appPath = [[[instance appPath] copy] autorelease];
    
    NSLog(@"GSWLocalMonitor: stopInstance: task=%s, appPath=%@", task ? "valid" : "nil", appPath);
    
    // Remove from registry
    NSUInteger index = [_instances indexOfObject:instance];
    if (index != NSNotFound) {
        [_instances removeObjectAtIndex:index];
        NSLog(@"GSWTaskD: stopInstance: removed instance from registry at index %lu", (unsigned long)index);
    }
    
    NSLog(@"GSWTaskD: stopInstance: about to release lock");
    [_instancesLock unlock];
    
    // Capture what we need before the instance is gone
    NSString *pathStr = appPath ? [NSString stringWithString:appPath] : @"unknown path";
    NSLog(@"GSWTaskD: stopInstance: released instances lock, pathStr=%@", pathStr);
    
    // Now terminate the task
    NSLog(@"GSWTaskD: stopInstance: sending termination request to %@", pathStr);
    [self logMessage:[NSString stringWithFormat:@"Sending termination request to %@", pathStr]];
    
    if (task) {
        NSLog(@"GSWTaskD: stopInstance: calling terminate on task");
        [task terminate];
        NSLog(@"GSWTaskD: stopInstance: terminate call completed");
        [task release];
    } else {
        NSLog(@"GSWTaskD: stopInstance: no task object, skipping terminate");
    }
    
    NSLog(@"GSWTaskD: stopInstance: instance stopped, returning YES");
    [self logMessage:[NSString stringWithFormat:@"Instance stopped: %@", appName]];
    
    [instance release];
    return YES;
}

- (BOOL)killInstance:(NSString *)appName
{
    [_instancesLock lock];
    
    AppInstance *instance = nil;
    for (AppInstance *inst in _instances) {
        if ([[inst appName] isEqualToString:appName]) {
            instance = inst;
            break;
        }
    }
    
    if (!instance) {
        [_instancesLock unlock];
        return NO;
    }
    
    // Retain the instance so it doesn't get deallocated when removed from array
    [instance retain];
    
    // Capture the task and path before removing from registry
    NSTask *task = [[instance task] retain];
    NSString *appPath = [[[instance appPath] copy] autorelease];
    
    // Remove from registry
    NSUInteger index = [_instances indexOfObject:instance];
    if (index != NSNotFound) {
        [_instances removeObjectAtIndex:index];
    }
    
    [_instancesLock unlock];
    
    // Now force terminate the task
    [self logMessage:[NSString stringWithFormat:@"Sending kill request to %@", appPath ? appPath : @"unknown path"]];
    
    if (task) {
        [task interrupt];
        [task release];
    }
    
    [self logMessage:[NSString stringWithFormat:@"Instance killed: %@", appName]];
    
    [instance release];
    return YES;
}

- (BOOL)restartInstance:(NSString *)appName
{
    [_instancesLock lock];
    
    // Find the instance and get its info
    AppInstance *instance = nil;
    for (AppInstance *inst in _instances) {
        if ([[inst appName] isEqualToString:appName]) {
            instance = inst;
            break;
        }
    }
    
    if (!instance) {
        [_instancesLock unlock];
        return NO;
    }
    
    // Retain the instance so it doesn't get deallocated when removed from array
    [instance retain];
    
    // Capture the info before removing from registry
    NSString *appPath = [[[instance appPath] copy] autorelease];
    int port = [instance port];
    
    // Remove instance from registry
    NSUInteger index = [_instances indexOfObject:instance];
    if (index != NSNotFound) {
        [_instances removeObjectAtIndex:index];
    }
    
    [_instancesLock unlock];
    
    // Stop the instance
    [self logMessage:[NSString stringWithFormat:@"Attempting to terminate instance: %@", appName]];
    
    // Restart the instance
    [self logMessage:[NSString stringWithFormat:@"Attempting to restart instance: %@", appName]];
    BOOL result = [self startInstance:appName atPath:appPath withPort:port andAdditionalArgs:nil];
    
    [instance release];
    return result;
}

- (void)updateInstance:(NSString *)appName
                  host:(NSString *)host
                  port:(NSString *)port
                 state:(NSString *)state
{
    [_instancesLock lock];
    
    NSLog(@"GSWLocalMonitor: updateInstance: called with appName='%@' host='%@' port='%@'", appName, host, port);
    NSLog(@"GSWLocalMonitor: updateInstance: current instance count: %lu", (unsigned long)[_instances count]);
    
    // Find existing instance by host and port (the unique identifier)
    // This allows multiple instances of the same app on different ports
    // and different apps on the same port if they're on different hosts
    AppInstance *instance = nil;
    for (AppInstance *inst in _instances) {
        NSLog(@"GSWLocalMonitor: updateInstance: checking instance: appPath='%@' port=%d", 
              [inst appPath], [inst port]);
        if ([[inst appPath] isEqualToString:host] && 
            [inst port] == [port intValue]) {
            instance = inst;
            NSLog(@"GSWLocalMonitor: updateInstance: found matching instance");
            break;
        }
    }
    
    if (instance == nil) {
        // Create new instance record
        NSLog(@"GSWLocalMonitor: updateInstance: creating new instance for host='%@' port='%@' appName='%@'", host, port, appName);
        instance = [[[AppInstance alloc] initWithName:appName atPath:host] autorelease];
        [instance setPort:[port intValue]];
        [_instances addObject:instance];
        NSLog(@"GSWLocalMonitor: updateInstance: new instance created with appName='%@' appPath='%@' port=%d", 
              [instance appName], [instance appPath], [instance port]);
    }
    
    // Update the instance state
    [instance setState:state];
    [instance setLastActivity:[NSDate date]];
    
    [_instancesLock unlock];
}

- (AppInstance *)instanceForHost:(NSString *)host port:(NSString *)port
{
    [_instancesLock lock];
    
    // Look up instance by host and port (the unique identifier)
    AppInstance *result = nil;
    for (AppInstance *instance in _instances) {
        if ([[instance appPath] isEqualToString:host] && 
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

- (void)setStatisticsInterval:(int)seconds
{
    [_instancesLock lock];
    _statisticsInterval = seconds;
    [_instancesLock unlock];
}

- (int)statisticsInterval
{
    [_instancesLock lock];
    int result = _statisticsInterval;
    [_instancesLock unlock];
    return result;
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
    NSString *appName = [instance appName];
    int port = [instance port];
    
    [self logMessage:[NSString stringWithFormat:@"Polling statistics for %@:%d", appName, port]];
    
    // Build URL for statistics endpoint
    NSString *urlString = [NSString stringWithFormat:@"http://localhost:%d/womp/instanceRequest?command=statistics", port];
    
    // Create and execute HTTP request
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]
                                                             cachePolicy:NSURLRequestUseProtocolCachePolicy
                                                         timeoutInterval:5.0];
    [request setHTTPMethod:@"GET"];
    
    NSHTTPURLResponse *response = nil;
    NSError *error = nil;
    NSData *responseData = [NSURLConnection sendSynchronousRequest:request
                                                  returningResponse:&response
                                                              error:&error];
    
    if (error || !responseData) {
        [self logError:[NSString stringWithFormat:@"Failed to get statistics from %@:%d - %@", appName, port, error]];
        [instance setStatisticsTimestamp:[NSDate date]];
        return;
    }
    
    // Parse JSON response
    NSError *jsonError = nil;
    NSDictionary *jsonDict = [NSJSONSerialization JSONObjectWithData:responseData options:0 error:&jsonError];
    
    if (jsonError || !jsonDict) {
        [self logError:[NSString stringWithFormat:@"Failed to parse statistics JSON from %@:%d - %@", appName, port, jsonError]];
        [instance setStatisticsTimestamp:[NSDate date]];
        return;
    }
    
    // Extract the queryInstanceResponse dictionary
    NSDictionary *statsDict = [jsonDict objectForKey:@"queryInstanceResponse"];
    
    if (statsDict) {
        [instance setStatistics:statsDict];
        [self logMessage:[NSString stringWithFormat:@"Updated statistics for %@:%d", appName, port]];
    } else {
        [self logError:[NSString stringWithFormat:@"No queryInstanceResponse in statistics response from %@:%d", appName, port]];
    }
    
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

- (void)logMessage:(NSString *)message
{
    NSLog(@"GSWTaskD: %@", message);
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