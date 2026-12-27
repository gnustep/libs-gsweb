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

// An instance is considered dead if it has not sent a lifebeat for this
// many seconds. The GSWeb default lifebeat interval is 30 seconds
// (GSWOPTVALUE_LifebeatInterval), so this allows for three missed beats
// before an instance is marked "not running".
static const NSTimeInterval GSWLifebeatTimeout = 90.0;

@implementation GSWLocalMonitor

- (id)init
{
  self = [super init];
  if (self)
    {
      _instances = [[NSMutableArray alloc] init];
      _instancesLock = [[NSRecursiveLock alloc] init];

      // Default log directory
      NSString *libraryPath
        = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,
                                              NSUserDomainMask, YES)[0];
      _logDirectory =
        [libraryPath stringByAppendingPathComponent:@"Logs/GSWTaskD"];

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
               onHost:(NSString *)host
             withPort:(int)port
    andAdditionalArgs:(NSArray *)additionalArgs
{
  // The bind host selects which of the machine's interfaces the app
  // listens on. The REST contract requires the host; default to
  // localhost defensively when none is given.
  if (host == nil || [host length] == 0)
    {
      host = @"localhost";
    }

  [_instancesLock lock];

  // Check if the instance is already running. The identity is
  // (host, appName, port). A record marked "not running" is a dead
  // instance that was kept in the registry for display; it must not
  // block a new launch, so it is replaced by the fresh instance.
  NSUInteger staleIndex = NSNotFound;
  for (AppInstance *instance in _instances)
    {
      if ([[instance host] isEqualToString:host] &&
          [[instance appName] isEqualToString:appName] &&
          [instance port] == port)
        {
          if ([[instance state] caseInsensitiveCompare:@"not running"]
              == NSOrderedSame)
            {
              staleIndex = [_instances indexOfObject:instance];
            }
          else
            {
              [_instancesLock unlock];
              [self logError:[NSString stringWithFormat:
                                         @"Instance already running: %@ on %@:%d",
                                         appName, host, port]];
              return NO;
            }
          break;
        }
    }

  if (staleIndex != NSNotFound)
    {
      [_instances removeObjectAtIndex:staleIndex];
      [self logMessage:[NSString stringWithFormat:
                                 @"Replacing not-running instance: %@ on %@:%d",
                                 appName, host, port]];
    }

  // A restart of an instance that registered through a lifebeat has no
  // app path on record (lifebeats carry no path). Fall back to the
  // standard bundle location so the relaunch can still build a command.
  if (appPath == nil)
    {
      appPath = [NSString
        stringWithFormat:@"/usr/local/GNUstep/Local/Library/WebApplications/"
                       @"%@.gswa/%@",
                       appName, appName];
    }

  // Build command line for GSWeb instance
  // Format: <appPath> -WOHost <bind-address> -WOPort <port>
  NSMutableArray *command = [[NSMutableArray alloc] init];
  [command addObject:appPath];
  [command addObject:@"-WOHost"];
  [command addObject:host];
  [command addObject:@"-WOPort"];
  [command addObject:[NSString stringWithFormat:@"%d", port]];
  [command addObjectsFromArray:additionalArgs];

  // Set up environment
  // Start with the current environment and add our specific variables
  NSMutableDictionary *env = [[NSMutableDictionary alloc] init];
  [env addEntriesFromDictionary:[[NSProcessInfo processInfo] environment]];
  [env setObject:appName forKey:@"WOApplicationName"];
  [env setObject:host forKey:@"WOHost"];
  [env setObject:[NSString stringWithFormat:@"%d", port] forKey:@"WOPort"];

  // Create and launch task
  NSTask *task = [[NSTask alloc] init];
  [task setLaunchPath:appPath];
  [task
    setArguments:[command
                   subarrayWithRange:NSMakeRange(
                                       1, [command count]
                                            - 1)]]; // Remove app path from args
  // setArguments: retained the array via ASSIGN, so drop our own reference.
  RELEASE(command);

  // Set the current directory to the WebApplications directory
  NSString *webApplicationsDir
    = @"/usr/local/GNUstep/Local/Library/WebApplications";
  [task setCurrentDirectoryPath:webApplicationsDir];

  [task setEnvironment:env];
  // setEnvironment: retained the dictionary via ASSIGN, so drop our own
  // reference.
  RELEASE(env);

  [task launch];

  // Create instance record
  AppInstance *instance =
    AUTORELEASE([[AppInstance alloc] initWithName:appName atPath:appPath]);
  [instance setHost:host];
  [instance setPort:port];
  // Store the task on the instance so stop/kill can terminate it. The
  // instance retains it via setTask: (ASSIGN), so drop our own reference
  // afterwards.
  [instance setTask:task];

  // Watch for unexpected termination: when the child process exits on its
  // own (crash, external kill), the reaper thread marks the instance
  // "not running" instead of leaving it reported as running forever. The
  // reaper owns its own reference to the task, because waitUntilExit needs
  // a live task object even after the instance leaves the registry.
  [task retain];
  [NSThread detachNewThreadSelector:@selector(reapTask:)
                          toTarget:self
                        withObject:task];

  RELEASE(task);

  [_instances addObject:instance];

  [_instancesLock unlock];

  [self logMessage:[NSString
                     stringWithFormat:@"New instance started: %@", appName]];

  return YES;
}

/**
 * Reaper thread for a taskd-launched instance.
 *
 * Blocks until the child process exits, then marks the instance "not
 * running" if it is still in the registry. An instance that the user
 * stopped or killed is already removed from the registry by then, and a
 * fresh launch on the same port owns a different task object, so the
 * pointer comparison below makes both cases no-ops.
 */
- (void)reapTask:(NSTask *)task
{
  ENTER_POOL

  // Block until the child process exits.
  [task waitUntilExit];

  [_instancesLock lock];

  // Find the instance that still owns this exact task object.
  AppInstance *instance = nil;
  for (AppInstance *inst in _instances)
    {
      if ([inst task] == task)
        {
          instance = inst;
          break;
        }
    }

  if (instance != nil)
    {
      [instance setState:@"not running"];
      [instance addDeath];
      [self
        logMessage:[NSString
                     stringWithFormat:
                       @"Instance exited unexpectedly: %@ on %@:%d "
                       @"(termination status %d)",
                       [instance appName], [instance host], [instance port],
                       [task terminationStatus]]];
    }

  [_instancesLock unlock];

  // Drop the reaper's own reference to the task.
  [task release];

  LEAVE_POOL
}

- (BOOL)stopInstance:(NSString *)appName
                host:(NSString *)host
                port:(NSString *)port
{
  NSLog(@"GSWLocalMonitor: stopInstance: entering method for %@ on %@:%@",
        appName, host, port);

  [_instancesLock lock];

  // An instance is identified by (host, appName, port).
  AppInstance *instance = nil;
  for (AppInstance *inst in _instances)
    {
      if ([[inst host] isEqualToString:host] &&
          [[inst appName] isEqualToString:appName] &&
          [inst port] == [port intValue])
        {
          instance = inst;
          break;
        }
    }

  // Retain the instance so it stays valid while the HTTP request runs
  // outside the lock.
  [instance retain];
  [_instancesLock unlock];

  if (!instance)
    {
      NSLog(@"GSWLocalMonitor: stopInstance: no instance found for %@ on %@:%@",
            appName, host, port);
      return NO;
    }

  // Graceful stop: ask the application to terminate itself through its
  // GSWeb admin endpoint. The app drains its sessions, reports willStop
  // to this taskd on the way out, and exits. The instance stays in the
  // registry (state "stopping", then "not running" once the lifebeats
  // stop or the reaper sees the task exit), so the monitor keeps showing
  // it. This works for instances that registered through a lifebeat and
  // that this taskd did not launch itself (no task pointer).
  BOOL success = [self sendWompCommand:@"terminate" toInstance:instance];

  if (success)
    {
      [self
        logMessage:[NSString
                     stringWithFormat:@"Sent graceful terminate to %@ on "
                                      @"%@:%@",
                                      appName, host, port]];
    }

  NSLog(@"GSWLocalMonitor: stopInstance: done, success=%d", success);

  [instance release];
  return success;
}

// Send a command to an instance's GSWeb admin endpoint
// (http://<host>:<port>/womp/instanceRequest?command=<cmd>). The endpoint
// lives on the instance's own bind port and accepts local requests only,
// which the taskd always is (it runs on the same machine as the apps it
// manages). Returns YES when the app answered (any HTTP response), NO when
// the connection failed (refused, timed out, ...).
- (BOOL)sendWompCommand:(NSString *)command toInstance:(AppInstance *)instance
{
  NSString *appName = [instance appName];
  NSString *host = [instance host]; // the host the app is bound to
  int       port = [instance port];

  // Fall back to localhost if host is not set
  if (host == nil || [host length] == 0)
    {
      host = @"localhost";
    }

  NSString *urlString
    = [NSString stringWithFormat:@"http://%@:%d/womp/instanceRequest?command=%@",
                                 host, port, command];

  NSMutableURLRequest *request
    = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]
                              cachePolicy:NSURLRequestUseProtocolCachePolicy
                          timeoutInterval:5.0];
  [request setHTTPMethod:@"GET"];

  NSHTTPURLResponse *response = nil;
  NSError           *error = nil;
  NSData *responseData = [NSURLConnection sendSynchronousRequest:request
                                              returningResponse:&response
                                                          error:&error];

  if (error || !responseData)
    {
      [self
        logError:[NSString
                   stringWithFormat:@"Failed to send '%@' command to %@ on "
                                    @"%@:%d - %@",
                                    command, appName, host, port, error]];
      return NO;
    }

  return YES;
}

- (BOOL)refuseNewSessionsForInstance:(NSString *)appName
                                host:(NSString *)host
                                port:(NSString *)port
{
  [_instancesLock lock];

  // An instance is identified by (host, appName, port).
  AppInstance *instance = nil;
  for (AppInstance *inst in _instances)
    {
      if ([[inst host] isEqualToString:host] &&
          [[inst appName] isEqualToString:appName] &&
          [inst port] == [port intValue])
        {
          instance = inst;
          break;
        }
    }

  [instance retain];
  [_instancesLock unlock];

  if (!instance)
    {
      [self
        logMessage:[NSString
                     stringWithFormat:@"refuseNewSessions: no instance found "
                                      @"for %@ on %@:%@",
                                      appName, host, port]];
      return NO;
    }

  BOOL success = [self sendWompCommand:@"refuse" toInstance:instance];

  if (success)
    {
      [instance setRefuseNewSessions:YES];
      [self
        logMessage:[NSString
                     stringWithFormat:@"%@ on %@:%@ now refuses new sessions",
                                      appName, host, port]];
    }

  [instance release];
  return success;
}

- (BOOL)acceptNewSessionsForInstance:(NSString *)appName
                                host:(NSString *)host
                                port:(NSString *)port
{
  [_instancesLock lock];

  // An instance is identified by (host, appName, port).
  AppInstance *instance = nil;
  for (AppInstance *inst in _instances)
    {
      if ([[inst host] isEqualToString:host] &&
          [[inst appName] isEqualToString:appName] &&
          [inst port] == [port intValue])
        {
          instance = inst;
          break;
        }
    }

  [instance retain];
  [_instancesLock unlock];

  if (!instance)
    {
      [self
        logMessage:[NSString
                     stringWithFormat:@"acceptNewSessions: no instance found "
                                      @"for %@ on %@:%@",
                                      appName, host, port]];
      return NO;
    }

  BOOL success = [self sendWompCommand:@"accept" toInstance:instance];

  if (success)
    {
      [instance setRefuseNewSessions:NO];
      [self
        logMessage:[NSString
                     stringWithFormat:@"%@ on %@:%@ accepts new sessions "
                                      @"again",
                                      appName, host, port]];
    }

  [instance release];
  return success;
}

- (BOOL)killInstance:(NSString *)appName
                host:(NSString *)host
                port:(NSString *)port
{
  [_instancesLock lock];

  // An instance is identified by (host, appName, port).
  AppInstance *instance = nil;
  for (AppInstance *inst in _instances)
    {
      if ([[inst host] isEqualToString:host] &&
          [[inst appName] isEqualToString:appName] &&
          [inst port] == [port intValue])
        {
          instance = inst;
          break;
        }
    }

  if (!instance)
    {
      [_instancesLock unlock];
      return NO;
    }

  // Retain the instance so it doesn't get deallocated when removed from array
  [instance retain];

  // Capture the task and path before removing from registry
  NSTask   *task = [[instance task] retain];
  NSString *appPath = [[[instance appPath] copy] autorelease];

  // Remove from registry
  NSUInteger index = [_instances indexOfObject:instance];
  if (index != NSNotFound)
    {
      [_instances removeObjectAtIndex:index];
    }

  [_instancesLock unlock];

  // Now force terminate the task
  [self
    logMessage:[NSString stringWithFormat:@"Sending kill request to %@",
                                          appPath ? appPath : @"unknown path"]];

  if (task)
    {
      [task interrupt];
      [task release];
    }

  [self logMessage:[NSString stringWithFormat:@"Instance killed: %@ on %@:%@",
                                              appName, host, port]];

  [instance release];
  return YES;
}

- (BOOL)restartInstance:(NSString *)appName
                   host:(NSString *)host
                   port:(NSString *)port
{
  [_instancesLock lock];

  // Find the instance and get its info. An instance is identified by
  // (host, appName, port).
  AppInstance *instance = nil;
  for (AppInstance *inst in _instances)
    {
      if ([[inst host] isEqualToString:host] &&
          [[inst appName] isEqualToString:appName] &&
          [inst port] == [port intValue])
        {
          instance = inst;
          break;
        }
    }

  if (!instance)
    {
      [_instancesLock unlock];
      return NO;
    }

  // Retain the instance so it doesn't get deallocated when removed from array
  [instance retain];

  // Capture the app path before removing from registry. The host and port
  // come from the parameters: the instance was matched on them.
  NSString *appPath = [[[instance appPath] copy] autorelease];
  int       portNum = [instance port];

  // Remove instance from registry
  NSUInteger index = [_instances indexOfObject:instance];
  if (index != NSNotFound)
    {
      [_instances removeObjectAtIndex:index];
    }

  [_instancesLock unlock];

  // Stop the instance
  [self logMessage:[NSString stringWithFormat:
                               @"Attempting to terminate instance: %@ on %@:%@",
                               appName, host, port]];

  // Restart the instance
  [self logMessage:[NSString stringWithFormat:
                               @"Attempting to restart instance: %@ on %@:%@",
                               appName, host, port]];
  BOOL result = [self startInstance:appName
                             atPath:appPath
                             onHost:host
                           withPort:portNum
                  andAdditionalArgs:nil];

  [instance release];
  return result;
}

- (void)updateInstance:(NSString *)appName
                  host:(NSString *)host
                  port:(NSString *)port
                 state:(NSString *)state
{
  [_instancesLock lock];

  NSLog(@"GSWLocalMonitor: updateInstance: called with appName='%@' host='%@' "
        @"port='%@'",
        appName, host, port);
  NSLog(@"GSWLocalMonitor: updateInstance: current instance count: %lu",
        (unsigned long) [_instances count]);

  // Find existing instance by host and port (the unique identifier)
  // This allows multiple instances of the same app on different ports
  // and different apps on the same port if they're on different hosts
  AppInstance *instance = nil;
  for (AppInstance *inst in _instances)
    {
      NSLog(@"GSWLocalMonitor: updateInstance: checking instance: host='%@' "
            @"port=%d",
            [inst host], [inst port]);
      if ([[inst host] isEqualToString:host] && [inst port] == [port intValue])
        {
          instance = inst;
          NSLog(@"GSWLocalMonitor: updateInstance: found matching instance");
          break;
        }
    }

  if (instance == nil)
    {
      // Create new instance record. The host is the bind address the app
      // registered with; the app path is not known from a lifebeat.
      NSLog(@"GSWLocalMonitor: updateInstance: creating new instance for "
            @"host='%@' port='%@' appName='%@'",
            host, port, appName);
      instance = [[[AppInstance alloc] initWithName:appName
                                             atPath:nil] autorelease];
      [instance setHost:host];
      [instance setPort:[port intValue]];
      [_instances addObject:instance];
      NSLog(@"GSWLocalMonitor: updateInstance: new instance created with "
            @"appName='%@' host='%@' port=%d",
            [instance appName], [instance host], [instance port]);
    }

  // A "hasStarted" message means the instance is freshly starting up. A
  // new instance always begins by accepting new sessions, so clear any
  // stale refuse flag left over from a previous run of this instance.
  // Without this, an instance that was refused and then restarted would
  // keep reporting the old refuse state in /list.
  if ([state isEqualToString:@"started"])
    {
      [instance setRefuseNewSessions:NO];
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
  for (AppInstance *instance in _instances)
    {
      if ([[instance host] isEqualToString:host] &&
          [instance port] == [port intValue])
        {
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

  if (_statisticsTimer)
    {
      [_statisticsTimer invalidate];
      RELEASE(_statisticsTimer);
      _statisticsTimer = nil;
    }

  _statisticsTimer =
    [[NSTimer scheduledTimerWithTimeInterval:_statisticsInterval
                                      target:self
                                    selector:@selector(pollStatistics:)
                                    userInfo:nil
                                     repeats:YES] retain];

  [_instancesLock unlock];
}

- (void)stopStatisticsPolling
{
  [_instancesLock lock];

  if (_statisticsTimer)
    {
      [_statisticsTimer invalidate];
      RELEASE(_statisticsTimer);
      _statisticsTimer = nil;
    }

  [_instancesLock unlock];
}

- (void)pollStatistics:(NSTimer *)timer
{
  NSArray *instances = [self allInstances];

  for (AppInstance *instance in instances)
    {
      [self checkInstanceHealth:instance];
      [self pollInstanceStatistics:instance];
    }
}

/**
 * Mark an instance "not running" if its lifebeats have stopped.
 *
 * The state is only ever updated by incoming WOMP messages, so an instance
 * that dies without sending willStop/willCrash (SIGKILL, power loss, ...)
 * would stay reported as "running" forever. If no lifebeat has arrived for
 * GSWLifebeatTimeout seconds, the instance is considered dead: its state is
 * set to "not running" and the death is recorded.
 *
 * Instances that were never seen alive (state "initialized") and instances
 * already marked dead are left alone, so a death is recorded only once.
 */
- (void)checkInstanceHealth:(AppInstance *)instance
{
  NSString *state = [instance state];

  // Only instances that were seen alive can go stale.
  if ([state caseInsensitiveCompare:@"running"] != NSOrderedSame &&
      [state caseInsensitiveCompare:@"started"] != NSOrderedSame)
    {
      return;
    }

  NSDate   *lastActivity = [instance lastActivity];
  NSTimeInterval elapsed = [lastActivity timeIntervalSinceNow];

  if (elapsed < -GSWLifebeatTimeout)
    {
      [_instancesLock lock];
      [instance setState:@"not running"];
      [instance addDeath];
      [_instancesLock unlock];

      [self
        logMessage:[NSString
                     stringWithFormat:
                       @"Instance marked not running: %@ on %@:%d "
                       @"(no lifebeat for %.0f seconds)",
                       [instance appName], [instance host], [instance port],
                       -elapsed]];
    }
}

- (void)pollInstanceStatistics:(AppInstance *)instance
{
  NSString *appName = [instance appName];
  NSString *host = [instance host]; // the host the app is bound to
  int       port = [instance port];

  // Fall back to localhost if host is not set
  if (host == nil || [host length] == 0)
    {
      host = @"localhost";
    }

  [self
    logMessage:[NSString stringWithFormat:@"Polling statistics for %@:%@:%d",
                                          appName, host, port]];

  // Build URL for statistics endpoint using the registered host
  NSString *urlString = [NSString
    stringWithFormat:@"http://%@:%d/womp/instanceRequest?command=statistics",
                     host, port];

  // Create and execute HTTP request
  NSMutableURLRequest *request =
    [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]
                            cachePolicy:NSURLRequestUseProtocolCachePolicy
                        timeoutInterval:5.0];
  [request setHTTPMethod:@"GET"];

  NSHTTPURLResponse *response = nil;
  NSError           *error = nil;
  NSData *responseData = [NSURLConnection sendSynchronousRequest:request
                                               returningResponse:&response
                                                           error:&error];

  if (error || !responseData)
    {
      [self
        logError:[NSString
                   stringWithFormat:@"Failed to get statistics from %@:%d - %@",
                                    appName, port, error]];
      [instance setStatisticsTimestamp:[NSDate date]];
      return;
    }

  // Parse JSON response
  NSError      *jsonError = nil;
  NSDictionary *jsonDict = [NSJSONSerialization JSONObjectWithData:responseData
                                                           options:0
                                                             error:&jsonError];

  if (jsonError || !jsonDict)
    {
      [self
        logError:[NSString stringWithFormat:
                             @"Failed to parse statistics JSON from %@:%d - %@",
                             appName, port, jsonError]];
      [instance setStatisticsTimestamp:[NSDate date]];
      return;
    }

  // Extract the queryInstanceResponse dictionary
  NSDictionary *statsDict = [jsonDict objectForKey:@"queryInstanceResponse"];

  if (statsDict)
    {
      [instance setStatistics:statsDict];
      [self
        logMessage:[NSString stringWithFormat:@"Updated statistics for %@:%d",
                                              appName, port]];
    }
  else
    {
      [self
        logError:[NSString stringWithFormat:@"No queryInstanceResponse in "
                                            @"statistics response from %@:%d",
                                            appName, port]];
    }

  [instance setStatisticsTimestamp:[NSDate date]];
}

- (NSString *)logFileForInstance:(AppInstance *)instance
{
  NSString *appName = [instance appName];
  NSString *port = [NSString stringWithFormat:@"%d", [instance port]];

  NSString *logFileName =
    [NSString stringWithFormat:@"%@_%@.log", appName, port];
  NSString *logsDirectory = [self logDirectory];

  NSString *logFilePath =
    [logsDirectory stringByAppendingPathComponent:logFileName];

  return logFilePath;
}

- (void)redirectOutputToLog:(AppInstance *)instance
{
  NSString     *logFile = [self logFileForInstance:instance];
  NSFileHandle *logHandle = [NSFileHandle fileHandleForWritingAtPath:logFile];
  if (logHandle)
    {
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

- (void)dealloc
{
  RELEASE(_instances);
  RELEASE(_instancesLock);
  RELEASE(_logDirectory);
  [_statisticsTimer invalidate];
  RELEASE(_statisticsTimer);
  DEALLOC
}

@end