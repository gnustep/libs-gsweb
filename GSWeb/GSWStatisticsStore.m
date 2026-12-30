/** GSWStatisticsStore.m - <title>GSWeb: Class GSWStatisticsStore</title>

   Copyright (C) 1999-2004 Free Software Foundation, Inc.

   Written by:	Manuel Guesdon <mguesdon@orange-concept.com>
   Date: 	Jan 1999

   $Revision$
   $Date$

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
**/

#include "config.h"

#include "GSWeb.h"
#include "ThreadSafeDictionary.h"

#include <sys/resource.h>
#include <unistd.h>
#include <GNUstepBase/NSObject+GNUstepBase.h>
#include <GNUstepBase/NSString+GNUstepBase.h>

//====================================================================
// Constants for moving average sample counts
static const int DefaultTransactionMovingAverageCount = 100;
static const int DefaultSessionMovingAverageCount = 10;

//====================================================================
@implementation GSWStatisticsStore

//--------------------------------------------------------------------
- (id)init
{
  // OK
  if ((self = [super init]))
    {
      _transactionMovingAverageSampleCount
        = DefaultTransactionMovingAverageCount;
      _sessionMovingAverageSampleCount = DefaultSessionMovingAverageCount;
      ASSIGN(_startDate, [NSDate date]);
      ASSIGN(_lastStatsDate, [NSDate date]);
      ASSIGN(_lastSessionStatisticsDate, [NSDate date]);
      _selfLock = [NSRecursiveLock new];

      // Initialize statistics dictionaries
      _pagesStatistics = [[ThreadSafeDictionary alloc] init];
      _pathsStatistics = [[ThreadSafeDictionary alloc] init];
      _directActionStatistics = [[ThreadSafeDictionary alloc] init];
      _webServiceStatistics = [[ThreadSafeDictionary alloc] init];
    };
  return self;
};

//--------------------------------------------------------------------
- (void)dealloc
{
  DESTROY(_selfLock);
  DESTROY(_maxActiveSessionsDate);
  DESTROY(_lastSessionStatistics);
  DESTROY(_startDate);
  DESTROY(_lastStatsDate);
  DESTROY(_lastSessionStatisticsDate);
  DESTROY(_initializationMemory);
  DESTROY(_pagesStatistics);
  DESTROY(_currentPage);
  DESTROY(_pathsStatistics);
  DESTROY(_logPath);
  DESTROY(_logCreationDate);
  DESTROY(_password);
  DESTROY(_directActionStatistics);
  DESTROY(_webServiceStatistics);
  [super dealloc];
};

//--------------------------------------------------------------------
- (void)unlock
{
  LoggedUnlock(_selfLock);
#ifndef NDEBUG
  _selfLockn--;
#endif
};

//--------------------------------------------------------------------
- (void)lock
{
  LoggedLockBeforeDate(_selfLock, GSW_LOCK_LIMIT);
#ifndef NDEBUG
  _selfLockn++;
#endif
};

//--------------------------------------------------------------------
- (id)statistics
{
  NSMutableDictionary *statDict = [NSMutableDictionary dictionary];

  // StartedAt
  [statDict setObject:_startDate forKey:GSWStatisticsKeyStartedAt];

  // Pages
  if (_pagesStatistics)
    {
      [statDict setObject:[_pagesStatistics snapshot] forKey:GSWStatisticsKeyPages];
    }

  // Direct actions
  if (_directActionStatistics)
    {
      [statDict setObject:[_directActionStatistics snapshot] forKey:GSWStatisticsKeyDirectActions];
    }

  // Details (per-path statistics)
  if (_pathsStatistics)
    {
      [statDict setObject:[_pathsStatistics snapshot] forKey:GSWStatisticsKeyDetails];
    }

  // Transactions
  NSMutableDictionary *transactionsDict = [NSMutableDictionary dictionary];

  // Transaction rate
  NSTimeInterval lastTime = [_lastStatsDate timeIntervalSinceReferenceDate];
  NSTimeInterval now = [[NSDate date] timeIntervalSinceReferenceDate];
  NSTimeInterval timeSinceLastStats = now - lastTime;

  [transactionsDict setObject:GSWIntNumber(_transactionsCount)
                       forKey:GSWStatisticsKeyTransactions];

  if (timeSinceLastStats > 0)
    {
      double rate = (_transactionsCount - _lastStatsTransactionsCount)
                    / timeSinceLastStats;
      [transactionsDict setObject:[NSNumber numberWithDouble:rate]
                           forKey:GSWStatisticsKeyTransactionRate];
    }
  else
    {
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyTransactionRate];
    }

  [transactionsDict setObject:GSWIntNumber(_transactionMovingAverageSampleCount)
                       forKey:GSWStatisticsKeySampleSizeForMovingAvg];

  // Transaction counts
  [transactionsDict setObject:GSWIntNumber(_componentActionTransactionsCount)
                       forKey:GSWStatisticsKeyComponentActionTransactions];

  if (_componentActionTransactionsCount > 0)
    {
      NSTimeInterval avgTime
        = _totalCATransactionTimeInterval / _componentActionTransactionsCount;
      [transactionsDict setObject:[NSNumber numberWithDouble:avgTime]
                           forKey:GSWStatisticsKeyComponentActionAvgTransactionTime];
    }
  else
    {
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyComponentActionAvgTransactionTime];
    }

  [transactionsDict setObject:GSWIntNumber(_directActionTransactionsCount)
                       forKey:GSWStatisticsKeyDirectActionTransactions];

  if (_directActionTransactionsCount > 0)
    {
      NSTimeInterval avgTime
        = _totalDATransactionTimeInterval / _directActionTransactionsCount;
      [transactionsDict setObject:[NSNumber numberWithDouble:avgTime]
                           forKey:GSWStatisticsKeyDirectActionAvgTransactionTime];
    }
  else
    {
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyDirectActionAvgTransactionTime];
    }

  [transactionsDict setObject:GSWIntNumber(_webServiceTransactionsCount)
                       forKey:GSWStatisticsKeyWebServiceTransactions];

  if (_webServiceTransactionsCount > 0)
    {
      NSTimeInterval avgTime
        = _totalWSTransactionTimeInterval / _webServiceTransactionsCount;
      [transactionsDict setObject:[NSNumber numberWithDouble:avgTime]
                           forKey:GSWStatisticsKeyWebServiceAvgTransactionTime];
    }
  else
    {
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyWebServiceAvgTransactionTime];
    }

  // Average and moving average idle time
  if (_movingAverageTransactionsCount > 0)
    {
      NSTimeInterval avgIdle
        = _totalIdleTimeInterval / _movingAverageTransactionsCount;
      [transactionsDict setObject:[NSNumber numberWithDouble:avgIdle]
                           forKey:GSWStatisticsKeyAvgIdleTime];

      NSTimeInterval movingIdle
        = _movingIdleTimeInterval / _movingAverageTransactionsCount;
      [transactionsDict setObject:[NSNumber numberWithDouble:movingIdle]
                           forKey:GSWStatisticsKeyMovingAvgIdleTime];
    }
  else
    {
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyAvgIdleTime];
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyMovingAvgIdleTime];
    }

  // Average and moving average transaction time
  if (_movingAverageTransactionsCount > 0)
    {
      NSTimeInterval avgTrans
        = _totalTransactionTimeInterval / _movingAverageTransactionsCount;
      [transactionsDict setObject:[NSNumber numberWithDouble:avgTrans]
                           forKey:GSWStatisticsKeyAvgTransactionTime];

      NSTimeInterval movingTrans
        = _movingTransactionTimeInterval / _movingAverageTransactionsCount;
      [transactionsDict setObject:[NSNumber numberWithDouble:movingTrans]
                           forKey:GSWStatisticsKeyMovingAvgTransactionTime];
    }
  else
    {
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyAvgTransactionTime];
      [transactionsDict setObject:[NSNumber numberWithDouble:0]
                           forKey:GSWStatisticsKeyMovingAvgTransactionTime];
    }

  [statDict setObject:transactionsDict forKey:GSWStatisticsKeyTransactions];

  // Sessions
  NSMutableDictionary *sessionsDict = [NSMutableDictionary dictionary];

  [sessionsDict setObject:GSWIntNumber(_sessionsCount)
                   forKey:GSWStatisticsKeyTotalSessionsCreated];

  int activeSessionsCount = [[GSWApplication application] _activeSessionsCount];
  [sessionsDict setObject:GSWIntNumber(activeSessionsCount)
                   forKey:GSWStatisticsKeyCurrentActiveSessions];

  [sessionsDict setObject:GSWIntNumber(_maxActiveSessionsCount)
                   forKey:GSWStatisticsKeyPeakActiveSessions];

  if (_maxActiveSessionsDate != nil)
    {
      [sessionsDict setObject:_maxActiveSessionsDate
                       forKey:GSWStatisticsKeyPeakActiveSessionsDate];
    }
  else
    {
      [sessionsDict setObject:[NSDate date]
                       forKey:GSWStatisticsKeyPeakActiveSessionsDate];
    }

  // Session rates
  if (timeSinceLastStats > 0)
    {
      double sessionRate
        = (_sessionsCount - _lastStatsSessionsCount) / timeSinceLastStats;
      [sessionsDict setObject:[NSNumber numberWithDouble:sessionRate]
                       forKey:GSWStatisticsKeySessionRate];
    }
  else
    {
      [sessionsDict setObject:[NSNumber numberWithDouble:0]
                       forKey:GSWStatisticsKeySessionRate];
    }

  // Average session life
  [sessionsDict setObject:[NSNumber numberWithDouble:_averageSessionLife]
                   forKey:GSWStatisticsKeyAvgSessionLife];

  [sessionsDict setObject:[NSNumber numberWithDouble:_movingAverageSessionLife]
                   forKey:GSWStatisticsKeyMovingAvgSessionLife];

  [sessionsDict setObject:GSWIntNumber(_sessionMovingAverageSampleCount)
                   forKey:GSWStatisticsKeySampleSizeForMovingAvg];

  // Average requests per session
  [sessionsDict setObject:[NSNumber numberWithDouble:_averageRequestsPerSession]
                   forKey:GSWStatisticsKeyAvgTransactionsPerSession];

  [sessionsDict
    setObject:[NSNumber numberWithDouble:_movingAverageRequestsPerSession]
       forKey:GSWStatisticsKeyMovingAvgTransactionsPerSession];

  // Memory usage
  [sessionsDict setObject:[self _averageSessionMemory]
                   forKey:GSWStatisticsKeyAvgMemoryPerSession];

  // Last session statistics
  if ([self _lastSessionStatistics])
    {
      [sessionsDict setObject:[self _lastSessionStatistics]
                       forKey:GSWStatisticsKeyLastSessionStatistics];
    }

  [statDict setObject:sessionsDict forKey:GSWStatisticsKeySessions];

  // Memory
  [statDict setObject:[self _memoryUsage] forKey:GSWStatisticsKeyMemory];

  return statDict;
};

//--------------------------------------------------------------------
- (int)sessionMovingAverageSampleSize
{
  return _sessionMovingAverageSampleCount;
};

//--------------------------------------------------------------------
- (void)setSessionMovingAverageSampleSize:(int)aSize
{
  _sessionMovingAverageSampleCount = aSize;
};

//--------------------------------------------------------------------
- (int)transactionMovingAverageSampleSize
{
  return _transactionMovingAverageSampleCount;
};

//--------------------------------------------------------------------
- (void)setTransactionMovingAverageSampleSize:(int)aSize
{
  _transactionMovingAverageSampleCount = aSize;
};

//--------------------------------------------------------------------
- (void)_purgePathsStatistics
{
  SYNCHRONIZED(self)
  {
    NSUInteger n = 2;

    for (;[_pathsStatistics count] > 100; n++)
      {
        NSEnumerator   *pathsEnum = [[_pathsStatistics allKeys] objectEnumerator];
        NSEnumerator   *pathsToRemoveEnum = nil;
        NSMutableArray *pathsToRemove = [NSMutableArray array];
        NSString       *path = nil;

        while ((path = [pathsEnum nextObject]))
          {
            // we have to store NSNumbers
            if ([[_pathsStatistics objectForKey:path] integerValue] < n)
              {
                [pathsToRemove addObject:path];
              }
          }
        pathsToRemoveEnum = [pathsToRemove objectEnumerator];

        while ((path = [pathsToRemoveEnum nextObject]))
          {
            [_pathsStatistics removeObjectForKey:path];
          }
      }
  }
  END_SYNCHRONIZED;
}

//--------------------------------------------------------------------
- (void)_updatePathsStatisticsWithPaths:(id)paths
{
  NSEnumerator *pathsEnum;
  NSString     *path = nil;

  [self _purgePathsStatistics];

  pathsEnum = [paths objectEnumerator];

  while ((path = [pathsEnum nextObject]))
    {
      // Per-key read-modify-write: two threads may read the same count
      // before both write +1, losing an increment. Acceptable for
      // statistics; an incrementKey:-style helper would make it exact.
      NSNumber *count = [_pathsStatistics objectForKey:path];

      if (count)
        {
          NSInteger integerValue = [count integerValue] + 1;
          [_pathsStatistics setObject:[NSNumber numberWithInteger:integerValue]
                               forKey:path];
        }
      else
        {
          [_pathsStatistics setObject:[NSNumber numberWithInteger:1]
                               forKey:path];
        }
    }
}

//--------------------------------------------------------------------
- (void)_sessionTerminating:(GSWSession *)aSession
{
  int            activeSessionsCount = 0;
  NSArray       *statistics = nil;
  NSDate        *sessionBirthDate = nil;
  NSTimeInterval sessionTimeOut = 0;
  int            sessionRequestCounter = 0;

  activeSessionsCount = [[GSWApplication application] _activeSessionsCount];
  statistics = [aSession statistics];
  sessionBirthDate = [aSession _birthDate];
  sessionTimeOut = [aSession timeOut];
  sessionRequestCounter = [aSession _requestCounter];

  // Store last session statistics
  if (statistics)
    {
      _lastSessionStatistics = [statistics retain];
      _lastSessionStatisticsDate = [NSDate date];
    }

  // Update paths statistics
  [self _updatePathsStatisticsWithPaths:statistics];

  // Calculate session life
  NSTimeInterval sessionLife =
    [[NSDate date] timeIntervalSinceReferenceDate] -
    [sessionBirthDate timeIntervalSinceReferenceDate];
  if (sessionTimeOut > 0)
    {
      sessionLife = MIN(sessionLife, sessionTimeOut);
    }

  // Update averages
  int sessionCount = _sessionsCount - 1;
  if (sessionCount > 0)
    {
      _averageSessionLife = ((_averageSessionLife * sessionCount) + sessionLife)
                            / (sessionCount + 1);
      _averageRequestsPerSession
        = ((_averageRequestsPerSession * sessionCount) + sessionRequestCounter)
          / (sessionCount + 1);
    }
  else
    {
      _averageSessionLife = sessionLife;
      _averageRequestsPerSession = sessionRequestCounter;
    }

  // Update moving average
  if (_sessionMovingAverageSampleCount > 0)
    {
      if (_movingAverageSessionsCount > 0)
        {
          _movingAverageSessionLife
            = ((_movingAverageSessionLife * (_movingAverageSessionsCount - 1))
               + sessionLife)
              / (double) _movingAverageSessionsCount;
          _movingAverageRequestsPerSession
            = (((_movingAverageRequestsPerSession
                 * (_movingAverageSessionsCount - 1))
                + sessionRequestCounter)
               / (double) _movingAverageSessionsCount);
        }
      else
        {
          _movingAverageSessionLife = sessionLife;
          _movingAverageRequestsPerSession = sessionRequestCounter;
        }

      _movingAverageSessionsCount++;
    }

  // Update session count
  _sessionsCount++;

  // Update active sessions count
  activeSessionsCount = [[GSWApplication application] _activeSessionsCount];
  _maxActiveSessionsCount = MAX(_maxActiveSessionsCount, activeSessionsCount);
  _maxActiveSessionsDate = [NSDate date];

  // Log session termination
  NSDebugMLLog(@"statistics",
               @"session terminating: active=%d birth=%@ timeout=%.0f "
               @"requests=%d",
               activeSessionsCount,
               (sessionBirthDate != nil) ? sessionBirthDate : @"(none)",
               sessionTimeOut, sessionRequestCounter);
};

//--------------------------------------------------------------------
- (void)sessionTerminating:(GSWSession *)aSession
{
  [self lock];
  NS_DURING { [self _sessionTerminating:aSession]; }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (void)_applicationCreatedSession:(GSWSession *)aSession
{
  // OK
  int activeSessionsCount = 0;
  [self lock];
  NS_DURING
  {
    activeSessionsCount = [[GSWApplication application] _activeSessionsCount];
    ASSIGN(_maxActiveSessionsDate, [NSDate date]);
    _maxActiveSessionsCount = max(activeSessionsCount, _maxActiveSessionsCount);
    _sessionsCount++; // ou activeSessionsCount
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (void)_applicationWillHandleRequest
{
  NSTimeInterval idleTimeInterval = 0;
  NSDate        *currentDate = nil;

  currentDate = [NSDate date];

  _transactionsCount++;

  _lastWillHandleRequestTimeInterval =
    [currentDate timeIntervalSinceDate:_startDate];

  idleTimeInterval
    = _lastWillHandleRequestTimeInterval - _lastDidHandleRequestTimeInterval;
  _totalIdleTimeInterval += idleTimeInterval;
  if (_transactionMovingAverageSampleCount > 0)
    {
      _movingAverageTransactionsCount++;
      _movingIdleTimeInterval += idleTimeInterval;
      if (_movingAverageTransactionsCount
          > _transactionMovingAverageSampleCount)
        {
          _movingIdleTimeInterval
            -= _movingIdleTimeInterval
               / (double) _transactionMovingAverageSampleCount;
        };
    };
};

//--------------------------------------------------------------------
- (void)applicationWillHandleDirectActionRequest
{
  [self lock];
  NS_DURING
  {
    _directActionTransactionsCount++;
    [self _applicationWillHandleRequest];
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (void)applicationWillHandleWebServiceRequest
{
  [self lock];
  NS_DURING
  {
    _webServiceTransactionsCount++;
    [self _applicationWillHandleRequest];
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (void)applicationWillHandleComponentActionRequest
{
  [self lock];
  NS_DURING
  {
    _componentActionTransactionsCount++;
    [self _applicationWillHandleRequest];
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

- (void)_updateHandlerStatistics:(ThreadSafeDictionary *)statistics
                         withKey:(NSString *)aKey
            handlingTimeInterval:(NSTimeInterval)handlingTimeInterval
{
  if (aKey)
    {
      NSNumber            *AvgRespTime = nil;
      NSNumber            *MinRespTime = nil;
      NSNumber            *MaxRespTime = nil;
      NSNumber            *Served = nil;
      double               AvgRespTimeValue = 0;
      double               MinRespTimeValue = 0;
      double               MaxRespTimeValue = 0;
      int                  ServedValue = 0;
      // Per-key read-modify-write: concurrent updates of the same key may
      // lose an update. Acceptable for statistics; writers hold _selfLock.
      NSMutableDictionary *statsForKey = [statistics objectForKey:aKey];

      if (statsForKey)
        {
          AvgRespTime = [statsForKey objectForKey:GSWStatisticsKeyAvgRespTime];
          MinRespTime = [statsForKey objectForKey:GSWStatisticsKeyMinRespTime];
          MaxRespTime = [statsForKey objectForKey:GSWStatisticsKeyMaxRespTime];
          Served = [statsForKey objectForKey:GSWStatisticsKeyServed];

          ServedValue = [Served intValue];
          if (MinRespTime)
            {
              MinRespTimeValue = [MinRespTime doubleValue];
              MinRespTimeValue = min(MinRespTimeValue, handlingTimeInterval);
            }
          else
            MinRespTimeValue = handlingTimeInterval;
          if (MaxRespTime)
            {
              MaxRespTimeValue = [MaxRespTime doubleValue];
              MaxRespTimeValue = max(MaxRespTimeValue, handlingTimeInterval);
            }
          else
            MaxRespTimeValue = handlingTimeInterval;
          if (AvgRespTime)
            {
              AvgRespTimeValue = [AvgRespTime doubleValue];
              AvgRespTimeValue
                = ((AvgRespTimeValue * ServedValue) + handlingTimeInterval)
                  / (ServedValue + 1);
            }
          else
            AvgRespTimeValue = handlingTimeInterval;
          ServedValue++;
        }
      else
        {
          statsForKey
            = (NSMutableDictionary *) [NSMutableDictionary dictionary];
          [statistics setObject:statsForKey forKey:aKey];
          AvgRespTimeValue = handlingTimeInterval;
          MinRespTimeValue = handlingTimeInterval;
          MaxRespTimeValue = handlingTimeInterval;
          ServedValue = 1;
        };
      AvgRespTime = [NSNumber numberWithDouble:AvgRespTimeValue];
      MinRespTime = [NSNumber numberWithDouble:MinRespTimeValue];
      MaxRespTime = [NSNumber numberWithDouble:MaxRespTimeValue];
      Served = GSWIntNumber(ServedValue);

      [statsForKey setObject:AvgRespTime forKey:GSWStatisticsKeyAvgRespTime];
      [statsForKey setObject:MinRespTime forKey:GSWStatisticsKeyMinRespTime];
      [statsForKey setObject:MaxRespTime forKey:GSWStatisticsKeyMaxRespTime];
      [statsForKey setObject:Served forKey:GSWStatisticsKeyServed];
    };
};

//--------------------------------------------------------------------
- (NSTimeInterval)_applicationDidHandleRequest
{
  NSTimeInterval handlingTimeInterval = 0;
  NSDate        *currentDate = nil;

  currentDate = [NSDate date];

  _lastDidHandleRequestTimeInterval =
    [currentDate timeIntervalSinceDate:_startDate];
  handlingTimeInterval
    = _lastDidHandleRequestTimeInterval - _lastWillHandleRequestTimeInterval;

  _totalTransactionTimeInterval += handlingTimeInterval;
  if (_transactionMovingAverageSampleCount > 0)
    {
      _movingTransactionTimeInterval += handlingTimeInterval;
      if (_movingAverageTransactionsCount
          > _transactionMovingAverageSampleCount)
        {
          _movingTransactionTimeInterval
            -= _movingTransactionTimeInterval
               / (NSTimeInterval) _transactionMovingAverageSampleCount;
        };
    }
  return handlingTimeInterval;
};

//--------------------------------------------------------------------
- (void)_applicationDidHandleComponentActionRequest
{
  NSTimeInterval handlingTimeInterval = [self _applicationDidHandleRequest];
  _totalCATransactionTimeInterval += handlingTimeInterval;
  [self _updateHandlerStatistics:_pagesStatistics
                         withKey:_currentPage
            handlingTimeInterval:handlingTimeInterval];
};

//--------------------------------------------------------------------
- (void)_applicationDidHandleDirectActionRequestWithKey:(NSString *)key
{
  NSTimeInterval handlingTimeInterval = [self _applicationDidHandleRequest];
  _totalDATransactionTimeInterval += handlingTimeInterval;
  [self _updateHandlerStatistics:_directActionStatistics
                         withKey:key
            handlingTimeInterval:handlingTimeInterval];
};

//--------------------------------------------------------------------
- (void)_applicationDidHandleWebServiceRequestWithActionNamed:
  (NSString *)actionName
{
  NSTimeInterval handlingTimeInterval = [self _applicationDidHandleRequest];
  _totalWSTransactionTimeInterval += handlingTimeInterval;
  [self _updateHandlerStatistics:_webServiceStatistics
                         withKey:actionName
            handlingTimeInterval:handlingTimeInterval];
};

//--------------------------------------------------------------------
- (void)applicationDidHandleComponentActionRequestWithPageNamed:
  (NSString *)pageName
{
  [self lock];
  NS_DURING { [self _applicationDidHandleComponentActionRequest]; }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (void)applicationDidHandleDirectActionRequestWithActionNamed:
  (NSString *)actionName
  fromActionClassNamed:(NSString *)actionClassName
{
  // OK
  NSString *key = actionName;
  if (actionClassName && [actionClassName length] > 0)
    key = [NSString stringWithFormat:@"%@.%@", actionClassName, actionName];

  [self lock];
  NS_DURING
  {
    [self _applicationDidHandleDirectActionRequestWithKey:key];
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (void)applicationDidHandleWebServiceRequestWithActionNamed:
  (NSString *)actionName
{
  [self lock];
  NS_DURING
  {
    [self _applicationDidHandleWebServiceRequestWithActionNamed:actionName];
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (NSString *)descriptionForResponse:(GSWResponse *)aResponse
                           inContext:(GSWContext *)aContext
{
  // OK
  GSWComponent *page = nil;
  NSString     *description = nil;
  [self lock];
  NS_DURING
  {
    page = [aContext page];
    if (_currentPage == nil)
      ASSIGN(_currentPage, GSWClassName_Redirect[GSWebNamingConv]);
    description = [page descriptionForResponse:aResponse inContext:aContext];
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
  return description;
};

//--------------------------------------------------------------------
- (void)recordStatisticsForResponse:(GSWResponse *)aResponse
                          inContext:(GSWContext *)aContext
{
  // OK
  GSWComponent *page = nil;
  NSString     *pageName = nil;
  [self lock];
  NS_DURING
  {
    page = [aContext page];
    pageName = [page name];
    ASSIGN(_currentPage, pageName);
    //[self _memoryUsage];//TODO Delete because it's Just for Test !
  }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
- (void)logString:(id)aString
{
  [self notImplemented:_cmd]; // TODOFN
};

//--------------------------------------------------------------------
- (double)logFileRotationFrequencyInDays
{
  return _logRotation;
};

//--------------------------------------------------------------------
- (NSString *)logFile
{
  // OK
  NSString *logFile = nil;
  [self lock];
  NS_DURING { logFile = _logPath; }
  NS_HANDLER
  {
    // TODO
    [self unlock];
    [localException raise];
  }
  NS_ENDHANDLER;
  [self unlock];
  return logFile;
};

//--------------------------------------------------------------------
- (void)setLogFile:(NSString *)logFile
  rotationFrequencyInDays:(NSTimeInterval)rotationFrequency
{
  ASSIGN(_logPath, logFile);
  _logRotation = rotationFrequency;
}

//--------------------------------------------------------------------
+ (NSString *)formatDescription:(NSString *)description
                    forResponse:(GSWResponse *)aResponse
                      inContext:(GSWContext *)aContext
{
  NSString *formattedDescr = nil;
  //  public String formatDescription(String s, WOResponse woresponse, WOContext
  //  wocontext)
  if (description)
    {
      GSWRequest *request = [aContext request];
      NSString   *remoteHost = nil;
      NSString   *remoteUser = nil;
      NSString   *requestMethod = nil;
      NSString   *httpVersion = nil;
      if (request)
        {
          remoteHost =
            [request headerForKey:GSWHTTPHeader_RemoteHost[GSWebNamingConv]];
          if ([remoteHost length] == 0)
            {
              remoteHost = [request
                headerForKey:GSWHTTPHeader_RemoteAddress[GSWebNamingConv]];
              if ([remoteHost length] == 0)
                remoteHost = @"-";
            };
          remoteUser =
            [request headerForKey:GSWHTTPHeader_RemoteUser[GSWebNamingConv]];
          if ([remoteHost length] == 0)
            {
              remoteUser = @"-";
            };
          requestMethod = [request method];
          httpVersion = [request httpVersion];
        }
      else
        {
          remoteHost = @"?";
          remoteUser = @"?";
          requestMethod = @"?";
          httpVersion = @"?";
        };
      description = [description stringByReplacingString:@" " withString:@"_"];
      formattedDescr = [NSString
        stringWithFormat:@"%@ - %@ [%@] \"%@ %@/%@ %@\" %u %u\n", remoteHost,
                         remoteUser, [NSDate date], requestMethod,
                         [[GSWApplication application] name], description,
                         httpVersion, (unsigned int) [aResponse status],
                         (unsigned int) [aResponse _contentDataLength]];
    };
  return formattedDescr;
};

//--------------------------------------------------------------------
- (NSString *)_password
{
  return _password;
};

//--------------------------------------------------------------------
- (NSDictionary *)_pathsStatistics
{
  return [_pathsStatistics snapshot];
};

//--------------------------------------------------------------------
- (NSDictionary *)_pagesStatistics
{
  return [_pagesStatistics snapshot];
};

//--------------------------------------------------------------------
- (id)_lastSessionStatistics
{
  return _lastSessionStatistics;
};

//--------------------------------------------------------------------
- (NSDictionary *)_memoryUsage
{
  struct rusage rusage;
  memset(&rusage, 0, sizeof(rusage));

  getrusage(RUSAGE_SELF, &rusage);

  NSMutableDictionary *memory = [NSMutableDictionary dictionary];

  // Add RSS (Resident Set Size)
  [memory setObject:[NSNumber numberWithLong:rusage.ru_maxrss]
             forKey:GSWStatisticsKeyResidentSetSize];

  return memory;
}

//--------------------------------------------------------------------
- (NSDictionary *)_averageSessionMemory
{
  if (_sessionsCount == 0)
    {
      return [NSMutableDictionary dictionary];
    }

  struct rusage rusage;
  memset(&rusage, 0, sizeof(rusage));

  getrusage(RUSAGE_SELF, &rusage);

  NSUInteger memoryPerSession = rusage.ru_maxrss / _sessionsCount;

  NSMutableDictionary *avg = [NSMutableDictionary dictionary];
  [avg setObject:[NSNumber numberWithLong:memoryPerSession]
          forKey:GSWStatisticsKeyResidentSetSize];

  return avg;
}

//--------------------------------------------------------------------
- (double)_movingAverageSessionLife
{
  return _movingAverageSessionLife;
};

//--------------------------------------------------------------------
- (double)_averageSessionLife
{
  return _averageSessionLife;
};

//--------------------------------------------------------------------
- (float)_movingAverageRequestsPerSession
{
  return _movingAverageRequestsPerSession;
};

//--------------------------------------------------------------------
- (float)_averageRequestsPerSession
{
  return _averageRequestsPerSession;
};

//--------------------------------------------------------------------
- (NSDate *)_maxActiveSessionsDate
{
  return _maxActiveSessionsDate;
};

//--------------------------------------------------------------------
- (int)_maxActiveSessionsCount
{
  return _maxActiveSessionsCount;
};

//--------------------------------------------------------------------
- (int)_sessionsCount
{
  return _sessionsCount;
};

//--------------------------------------------------------------------
- (double)_movingAverageTransactionTime
{
  NSAssert(_movingAverageTransactionsCount != 0,
           @"movingAverageTransactionsCount==0");
  return _movingTransactionTimeInterval / _movingAverageTransactionsCount; //?
};

//--------------------------------------------------------------------
- (double)_movingAverageIdleTime
{
  NSAssert(_movingAverageTransactionsCount != 0,
           @"movingAverageTransactionsCount==0");
  return _movingIdleTimeInterval / _movingAverageTransactionsCount; //??
};

//--------------------------------------------------------------------
- (double)_averageCATransactionTime
{
  NSAssert(_movingAverageTransactionsCount != 0,
           @"movingAverageTransactionsCount==0");
  return _totalCATransactionTimeInterval / _movingAverageTransactionsCount; //??
};

//--------------------------------------------------------------------
- (double)_averageDATransactionTime
{
  NSAssert(_movingAverageTransactionsCount != 0,
           @"movingAverageTransactionsCount==0");
  return _totalDATransactionTimeInterval / _movingAverageTransactionsCount; //??
};

//--------------------------------------------------------------------
- (double)_averageTransactionTime
{
  NSAssert(_movingAverageTransactionsCount != 0,
           @"movingAverageTransactionsCount==0");
  return _totalTransactionTimeInterval / _movingAverageTransactionsCount; //?
};

//--------------------------------------------------------------------
- (double)_averageIdleTime
{
  NSAssert(_movingAverageTransactionsCount != 0,
           @"movingAverageTransactionsCount==0");
  return _totalIdleTimeInterval / _movingAverageTransactionsCount; //??
};

//--------------------------------------------------------------------
- (int)_directActionTransactionsCount
{
  return _directActionTransactionsCount;
};

//--------------------------------------------------------------------
- (int)_componentActionTransactionsCount
{
  return _componentActionTransactionsCount;
};

//--------------------------------------------------------------------
- (int)_transactionsCount
{
  return _transactionsCount;
};

//--------------------------------------------------------------------
- (BOOL)validateLogin:(id)aLogin forSession:(id)aSession
{
  [self notImplemented:_cmd]; // TODOFN
  return NO;
};

//--------------------------------------------------------------------
- (void)setPassword:(NSString *)aPassword
{
  ASSIGN(_password, aPassword);
};

//--------------------------------------------------------------------
- (BOOL)validateLogin:(id)aLogin
{
  [self notImplemented:_cmd]; // TODOFN
  return NO;
};

//--------------------------------------------------------------------
+ (id)timeIntervalDescription:(double)aTimeInterval
{
  [self notImplemented:_cmd]; // TODOFN
  return nil;
};

//--------------------------------------------------------------------
@end
