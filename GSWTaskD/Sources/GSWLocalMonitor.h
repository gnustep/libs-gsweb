/** GSWLocalMonitor.h - <title>GSWTaskD: Class GSWLocalMonitor</title>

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

#import <Foundation/Foundation.h>

@class AppInstance;

/**
 * GSWLocalMonitor manages local GSWeb application instances.
 * It handles starting, stopping, and monitoring GSWeb instances.
 */
@interface GSWLocalMonitor : NSObject
{
    NSMutableArray *_instances;
    NSRecursiveLock *_instancesLock;
    
    NSString *_logDirectory;
    
    NSTimer *_statisticsTimer;
    int _statisticsInterval;
}

/**
 * Initialize the local monitor.
 */
- (id)init;

/**
 * Set the log directory for instance output.
 */
- (void)setLogDirectory:(NSString *)path;

/**
 * Get the log directory.
 */
- (NSString *)logDirectory;

/**
 * Start a GSWeb application instance.
 */
- (BOOL)startInstance:(NSString *)appName
               atPath:(NSString *)appPath
              withPort:(int)port
     andAdditionalArgs:(NSArray *)additionalArgs;

/**
 * Stop a GSWeb application instance.
 */
- (BOOL)stopInstance:(NSString *)appName;

/**
 * Kill a GSWeb application instance forcefully.
 */
- (BOOL)killInstance:(NSString *)appName;

/**
 * Restart a GSWeb application instance.
 */
- (BOOL)restartInstance:(NSString *)appName;

/**
 * Update instance information (called by WOMP handler).
 */
- (void)updateInstance:(NSString *)appName
                  host:(NSString *)host
                  port:(NSString *)port
                 state:(NSString *)state;

/**
 * Get an instance by name and port.
 */
- (AppInstance *)instanceForHost:(NSString *)host port:(NSString *)port;

/**
 * Get all managed instances.
 */
- (NSArray *)allInstances;

/**
 * Send a command to a GSWeb application instance.
 */
- (NSDictionary *)sendCommand:(NSString *)command
                     toInstance:(NSString *)appName
                       withArgs:(NSArray *)args;

/**
 * Set the statistics polling interval in seconds.
 */
- (void)setStatisticsInterval:(int)seconds;

/**
 * Get the statistics polling interval.
 */
- (int)statisticsInterval;

/**
 * Start statistics polling timer.
 */
- (void)startStatisticsPolling;

/**
 * Stop statistics polling timer.
 */
- (void)stopStatisticsPolling;

/**
 * Poll statistics for an instance.
 */
- (void)pollInstanceStatistics:(AppInstance *)instance;

/**
 * Get log file path for an instance.
 */
- (NSString *)logFileForInstance:(AppInstance *)instance;

/**
 * Redirect output to log file for an instance.
 */
- (void)redirectOutputToLog:(AppInstance *)instance;

/**
  * Log an informational message.
  */
- (void)logMessage:(NSString *)message;

/**
  * Log an error message.
  */
- (void)logError:(NSString *)error;

@end