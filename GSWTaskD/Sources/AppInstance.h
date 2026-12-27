/** AppInstance.h - <title>GSWTaskD: Class AppInstance</title>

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

/**
 * AppInstance represents a GSWeb application instance managed by the task
 * daemon. This is a data container that holds instance configuration and state.
 */
@interface AppInstance : NSObject
{
  NSString *_appName;
  NSString *_appPath;
  NSString *_host;
  int       _port;
  NSInteger _instanceID;

  BOOL _refuseNewSessions;
  int  _activeSessions;
  int  _maxSessions;
  int  _totalTransactions;

  NSMutableArray *_deaths;
  NSDate         *_nextShutdown;

  NSMutableDictionary *_statistics;
  NSDate              *_statisticsTimestamp;

  NSTask   *_task;
  NSString *_state;
  NSDate   *_lastActivity;
  NSString *_commandPath;
}

/**
 * Initialize with application name and path.
 */
- (instancetype)initWithName:(NSString *)appName atPath:(NSString *)appPath;

/**
 * Get the application name.
 */
- (NSString *)appName;

/**
 * Get the application path.
 */
- (NSString *)appPath;

/**
 * Get the host (network interface/address) the instance is bound to.
 */
- (NSString *)host;

/**
 * Set the host (network interface/address) the instance is bound to.
 */
- (void)setHost:(NSString *)host;

/**
 * Get the port number.
 */
- (int)port;

/**
 * Set the port number.
 */
- (void)setPort:(int)port;

/**
 * Get the instance ID.
 */
- (NSInteger)instanceID;

/**
 * Set the instance ID.
 */
- (void)setInstanceID:(NSInteger)identifier;

/**
 * Get the number of active sessions.
 */
- (int)activeSessions;

/**
 * Set the number of active sessions.
 */
- (void)setActiveSessions:(int)sessions;

/**
 * Get the maximum number of sessions.
 */
- (int)maxSessions;

/**
 * Set the maximum number of sessions.
 */
- (void)setMaxSessions:(int)sessions;

/**
 * Get the total number of transactions.
 */
- (int)totalTransactions;

/**
 * Set the total number of transactions.
 */
- (void)setTotalTransactions:(int)transactions;

/**
 * Check if instance refuses new sessions.
 */
- (BOOL)refuseNewSessions;

/**
 * Set the refuse new sessions flag.
 */
- (void)setRefuseNewSessions:(BOOL)flag;

/**
 * Get the next scheduled shutdown time.
 */
- (NSDate *)nextShutdown;

/**
 * Set the next scheduled shutdown time.
 */
- (void)setNextShutdown:(NSDate *)date;

/**
 * Get the death history.
 */
- (NSArray *)deaths;

/**
 * Add a death to the history.
 */
- (void)addDeath;

/**
 * Remove all deaths from the history.
 */
- (void)removeAllDeaths;

/**
 * Prune old deaths (files > 30 days old).
 */
- (void)pruneDeadDeaths;

/**
 * Get the statistics dictionary.
 */
- (NSDictionary *)statistics;

/**
 * Set the statistics dictionary.
 */
- (void)setStatistics:(NSDictionary *)stats;

/**
 * Get the statistics timestamp.
 */
- (NSDate *)statisticsTimestamp;

/**
 * Set the statistics timestamp.
 */
- (void)setStatisticsTimestamp:(NSDate *)timestamp;

/**
 * Clear the statistics.
 */
- (void)clearStatistics;

/**
 * Get the NSTask associated with the instance.
 */
- (NSTask *)task;

/**
 * Set the NSTask for the instance.
 */
- (void)setTask:(NSTask *)task;

/**
 * Get the current state of the instance.
 */
- (NSString *)state;

/**
 * Set the current state of the instance.
 */
- (void)setState:(NSString *)state;

/**
 * Get the last activity timestamp.
 */
- (NSDate *)lastActivity;

/**
 * Set the last activity timestamp.
 */
- (void)setLastActivity:(NSDate *)date;

/**
 * Get the command path associated with the instance.
 */
- (NSString *)commandPath;

/**
 * Set the command path for the instance.
 */
- (void)setCommandPath:(NSString *)path;

/**
 * Get a dictionary representation of the instance.
 */
- (NSDictionary *)dictionary;

@end