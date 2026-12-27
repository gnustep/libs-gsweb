/** AppInstance.m - <title>GSWTaskD: Class AppInstance</title>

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

#import "AppInstance.h"

@implementation AppInstance

- (instancetype)initWithName:(NSString *)appName atPath:(NSString *)appPath
{
  self = [super init];
  if (self)
    {
      NSLog(@"AppInstance: initWithName:appName='%@' atPath='%@'", appName,
            appPath);
      ASSIGN(_appName, appName);
      ASSIGN(_appPath, appPath);
      _host = nil;
      _port = 0;
      _instanceID = 0;
      _refuseNewSessions = NO;
      _activeSessions = 0;
      _maxSessions = 100;
      _totalTransactions = 0;
      _statistics = [[NSMutableDictionary alloc] init];
      _statisticsTimestamp = [[NSDate alloc] init];
      _deaths = [[NSMutableArray alloc] init];
      _nextShutdown = [[NSDate alloc] init];
      _state = @"initialized";
      _lastActivity = [[NSDate alloc] init];
      // _commandPath starts out as the same string as _appPath. Retain it
      // like every other owned ivar so the RELEASE in dealloc is balanced;
      // assigning it without a retain over-released appPath on every
      // dealloc.
      ASSIGN(_commandPath, appPath);
      NSLog(@"AppInstance: initialized with _appName='%@' _appPath='%@'",
            _appName, _appPath);
    }
  return self;
}

- (void)dealloc
{
  RELEASE(_appName);
  RELEASE(_appPath);
  RELEASE(_host);
  RELEASE(_statistics);
  RELEASE(_statisticsTimestamp);
  RELEASE(_deaths);
  RELEASE(_nextShutdown);
  RELEASE(_task);
  RELEASE(_state);
  RELEASE(_lastActivity);
  RELEASE(_commandPath);
  DEALLOC
}

- (NSString *)appName
{
  return _appName;
}

- (NSString *)appPath
{
  return _appPath;
}

- (NSString *)host
{
  return _host;
}

- (void)setHost:(NSString *)host
{
  ASSIGN(_host, host);
}

- (int)port
{
  return _port;
}

- (void)setPort:(int)port
{
  _port = port;
}

- (NSInteger)instanceID
{
  return _instanceID;
}

- (void)setInstanceID:(NSInteger)instanceID
{
  _instanceID = instanceID;
}

- (int)activeSessions
{
  return _activeSessions;
}

- (void)setActiveSessions:(int)activeSessions
{
  _activeSessions = activeSessions;
}

- (int)maxSessions
{
  return _maxSessions;
}

- (void)setMaxSessions:(int)maxSessions
{
  _maxSessions = maxSessions;
}

- (int)totalTransactions
{
  return _totalTransactions;
}

- (void)setTotalTransactions:(int)totalTransactions
{
  _totalTransactions = totalTransactions;
}

- (BOOL)refuseNewSessions
{
  return _refuseNewSessions;
}

- (void)setRefuseNewSessions:(BOOL)refuseNewSessions
{
  _refuseNewSessions = refuseNewSessions;
}

- (NSDate *)nextShutdown
{
  return _nextShutdown;
}

- (void)setNextShutdown:(NSDate *)nextShutdown
{
  ASSIGN(_nextShutdown, nextShutdown);
}

- (NSArray *)deaths
{
  return _deaths;
}

- (void)addDeath
{
  [_deaths addObject:[NSDate date]];
}

- (void)removeAllDeaths
{
  [_deaths removeAllObjects];
}

- (void)pruneDeadDeaths
{
  [self pruneDeadDeaths:30];
}

- (void)pruneDeadDeaths:(int)daysOld
{
  NSDate *cutoffDate =
    [NSDate dateWithTimeIntervalSinceNow:-(60 * 60 * 24 * daysOld)];

  NSMutableArray *keeps = [NSMutableArray array];
  for (NSDate *death in _deaths)
    {
      if ([death compare:cutoffDate] == NSOrderedDescending)
        {
          // If the event happened within the last 30 days, it still needs to be
          // kept.
          [keeps addObject:death];
        }
    }
  [_deaths setArray:keeps];
}

- (void)setStatistics:(NSDictionary *)stats
{
  [_statistics setDictionary:stats];
  [_statistics removeObjectForKey:@"AppInstance"];
  if (_appName)
    {
      [_statistics setObject:_appName forKey:@"Name"];
    }
  if (_appPath)
    {
      [_statistics setObject:_appPath forKey:@"Path"];
    }
  [_statistics setObject:[NSNumber numberWithInt:_port] forKey:@"Type"];
  [_statistics setObject:@"AppInstance" forKey:@"Class"];
  [_statistics setObject:[NSNumber numberWithInt:_activeSessions]
                  forKey:@"ActiveSessions"];
  [_statistics setObject:[NSNumber numberWithInt:_activeSessions]
                  forKey:@"WorkerCount"];
  [_statistics setObject:[NSNumber numberWithInt:_totalTransactions]
                  forKey:@"TotalTransactions"];
  [_statistics setObject:[NSNumber numberWithInt:_totalTransactions]
                  forKey:@"AverageTransactionTime"];

  [_statistics setObject:[NSNumber numberWithInt:_maxSessions]
                  forKey:@"Capacity"];
}

- (NSDictionary *)statistics
{
  return _statistics;
}

- (NSDate *)statisticsTimestamp
{
  return _statisticsTimestamp;
}

- (void)setStatisticsTimestamp:(NSDate *)statisticsTimestamp
{
  ASSIGN(_statisticsTimestamp, statisticsTimestamp);
}

- (void)clearStatistics
{
  [_statistics removeAllObjects];
  [_statisticsTimestamp release];
  _statisticsTimestamp = [[NSDate alloc] init];
}

- (NSTask *)task
{
  return _task;
}

- (void)setTask:(NSTask *)task
{
  ASSIGN(_task, task);
}

- (NSString *)state
{
  return _state;
}

- (void)setState:(NSString *)state
{
  ASSIGN(_state, state);
}

- (NSDate *)lastActivity
{
  return _lastActivity;
}

- (void)setLastActivity:(NSDate *)date
{
  ASSIGN(_lastActivity, date);
}

- (NSString *)commandPath
{
  return _commandPath;
}

- (void)setCommandPath:(NSString *)path
{
  ASSIGN(_commandPath, path);
}

- (NSDictionary *)dictionary
{
  NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];

  if (_appName)
    {
      [dict setObject:_appName forKey:@"appName"];
    }
  if (_appPath)
    {
      [dict setObject:_appPath forKey:@"appPath"];
    }
  if (_host)
    {
      [dict setObject:_host forKey:@"host"];
    }
  if (_port)
    {
      [dict setObject:[NSNumber numberWithInt:_port] forKey:@"port"];
    }
  if (_instanceID)
    {
      [dict setObject:[NSNumber numberWithInt:_instanceID]
               forKey:@"instanceID"];
    }
  if (_maxSessions)
    {
      [dict setObject:[NSNumber numberWithInt:_maxSessions]
               forKey:@"maxSessions"];
    }

  return [dict autorelease];
}

@end