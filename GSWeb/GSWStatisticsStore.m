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
-(id)init
{
  //OK
  if ((self=[super init]))
    {
      _transactionMovingAverageSampleCount = DefaultTransactionMovingAverageCount;
      _sessionMovingAverageSampleCount = DefaultSessionMovingAverageCount;
      ASSIGN(_startDate, [NSDate date]);
      ASSIGN(_lastStatsDate, [NSDate date]);
      ASSIGN(_lastSessionStatisticsDate, [NSDate date]);
      _selfLock = [NSRecursiveLock new];
      
      // Initialize date formatter for ISO8601 format
      _dateFormatter = [[NSDateFormatter alloc] init];
      [_dateFormatter setTimeZone:[NSTimeZone timeZoneWithName:@"GMT"]];
      [_dateFormatter setDateFormat:@"yyyy'-'MM'-'dd'T'HH':'mm':'ss'Z'"];
      
      // Initialize statistics dictionaries
      _pagesStatistics = [[NSMutableDictionary alloc] init];
      _pathsStatistics = [[NSMutableDictionary alloc] init];
      _directActionStatistics = [[NSMutableDictionary alloc] init];
      _webServiceStatistics = [[NSMutableDictionary alloc] init];
    };
  return self;
};

//--------------------------------------------------------------------
-(void)dealloc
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
  DESTROY(_dateFormatter);
  [super dealloc];
};

//--------------------------------------------------------------------
-(NSString*)_stringFromDate:(NSDate*)date
{
  if (date == nil) {
    return nil;
  }
  
  return [_dateFormatter stringFromDate:date];
}

//--------------------------------------------------------------------
-(void)unlock
{
  LoggedUnlock(_selfLock);
#ifndef NDEBUG
  _selfLockn--;
#endif
};

//--------------------------------------------------------------------
-(void)lock
{
  LoggedLockBeforeDate(_selfLock, GSW_LOCK_LIMIT);
#ifndef NDEBUG
  _selfLockn++;
#endif
};

//--------------------------------------------------------------------
-(id)statistics
{
  NSMutableDictionary *statDict = [NSMutableDictionary dictionary];
  
  // StartedAt
  [statDict setObject:[self _stringFromDate:_startDate]
               forKey:@"StartedAt"];
  
  // Pages
  if (_pagesStatistics) {
    [statDict setObject:_pagesStatistics forKey:@"Pages"];
  }
  
  // Transactions
  NSMutableDictionary *transactionsDict = [NSMutableDictionary dictionary];
  
  // Transaction rate
  NSTimeInterval lastTime = [_lastStatsDate timeIntervalSinceReferenceDate];
  NSTimeInterval now = [[NSDate date] timeIntervalSinceReferenceDate];
  NSTimeInterval timeSinceLastStats = now - lastTime;
  
  [transactionsDict setObject:GSWIntToNSString(_transactionsCount)
                        forKey:@"Transactions"];
  
  if (timeSinceLastStats > 0) {
    double rate = (_transactionsCount - _lastStatsTransactionsCount) / timeSinceLastStats;
    [transactionsDict setObject:[NSNumber numberWithDouble:rate]
                          forKey:@"Transaction Rate"];
  } else {
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Transaction Rate"];
  }
  
  [transactionsDict setObject:GSWIntToNSString(_transactionMovingAverageSampleCount)
                        forKey:@"Sample Size For Moving Avg."];
  
  // Transaction counts
  [transactionsDict setObject:GSWIntToNSString(_componentActionTransactionsCount)
                        forKey:@"Component Action Transactions"];
  
  if (_componentActionTransactionsCount > 0) {
    NSTimeInterval avgTime = _totalCATransactionTimeInterval / _componentActionTransactionsCount;
    [transactionsDict setObject:[NSNumber numberWithDouble:avgTime]
                          forKey:@"Component Action  Avg. Transaction Time"];
  } else {
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Component Action  Avg. Transaction Time"];
  }
  
  [transactionsDict setObject:GSWIntToNSString(_directActionTransactionsCount)
                        forKey:@"Direct Action Transactions"];
  
  if (_directActionTransactionsCount > 0) {
    NSTimeInterval avgTime = _totalDATransactionTimeInterval / _directActionTransactionsCount;
    [transactionsDict setObject:[NSNumber numberWithDouble:avgTime]
                          forKey:@"Direct Action Avg. Transaction Time"];
  } else {
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Direct Action Avg. Transaction Time"];
  }
  
  [transactionsDict setObject:GSWIntToNSString(_webServiceTransactionsCount)
                        forKey:@"Web Service Transactions"];
  
  if (_webServiceTransactionsCount > 0) {
    NSTimeInterval avgTime = _totalWSTransactionTimeInterval / _webServiceTransactionsCount;
    [transactionsDict setObject:[NSNumber numberWithDouble:avgTime]
                          forKey:@"Web Service Avg. Transaction Time"];
  } else {
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Web Service Avg. Transaction Time"];
  }
  
  // Average and moving average idle time
  if (_movingAverageTransactionsCount > 0) {
    NSTimeInterval avgIdle = _totalIdleTimeInterval / _movingAverageTransactionsCount;
    [transactionsDict setObject:[NSNumber numberWithDouble:avgIdle]
                          forKey:@"Avg. Idle Time"];
    
    NSTimeInterval movingIdle = _movingIdleTimeInterval / _movingAverageTransactionsCount;
    [transactionsDict setObject:[NSNumber numberWithDouble:movingIdle]
                          forKey:@"Moving Avg. Idle Time"];
  } else {
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Avg. Idle Time"];
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Moving Avg. Idle Time"];
  }
  
  // Average and moving average transaction time
  if (_movingAverageTransactionsCount > 0) {
    NSTimeInterval avgTrans = _totalTransactionTimeInterval / _movingAverageTransactionsCount;
    [transactionsDict setObject:[NSNumber numberWithDouble:avgTrans]
                          forKey:@"Avg. Transaction Time"];
    
    NSTimeInterval movingTrans = _movingTransactionTimeInterval / _movingAverageTransactionsCount;
    [transactionsDict setObject:[NSNumber numberWithDouble:movingTrans]
                          forKey:@"Moving Avg. Transaction Time"];
  } else {
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Avg. Transaction Time"];
    [transactionsDict setObject:[NSNumber numberWithDouble:0]
                          forKey:@"Moving Avg. Transaction Time"];
  }
  
  [statDict setObject:transactionsDict forKey:@"Transactions"];
  
  // Sessions
  NSMutableDictionary *sessionsDict = [NSMutableDictionary dictionary];
  
  [sessionsDict setObject:GSWIntToNSString(_sessionsCount)
                    forKey:@"Total Sessions Created"];
  
  int activeSessionsCount = [[GSWApplication application] _activeSessionsCount];
  [sessionsDict setObject:GSWIntToNSString(activeSessionsCount)
                    forKey:@"Current Active Sessions"];
  
  [sessionsDict setObject:GSWIntToNSString(_maxActiveSessionsCount)
                    forKey:@"Peak Active Sessions"];
  
  if (_maxActiveSessionsDate != nil) {
    [sessionsDict setObject:[self _stringFromDate:_maxActiveSessionsDate]
                      forKey:@"Peak Active Sessions Date"];
  } else {
    [sessionsDict setObject:[self _stringFromDate:[NSDate date]]
                      forKey:@"Peak Active Sessions Date"];
  }
  
  // Session rates
  if (timeSinceLastStats > 0) {
    double sessionRate = (_sessionsCount - _lastStatsSessionsCount) / timeSinceLastStats;
    [sessionsDict setObject:[NSNumber numberWithDouble:sessionRate]
                      forKey:@"Session Rate"];
  } else {
    [sessionsDict setObject:[NSNumber numberWithDouble:0]
                      forKey:@"Session Rate"];
  }
  
  // Average session life
  [sessionsDict setObject:[NSNumber numberWithDouble:_averageSessionLife]
                    forKey:@"Avg. Session Life"];
  
  [sessionsDict setObject:[NSNumber numberWithDouble:_movingAverageSessionLife]
                    forKey:@"Moving Avg. Session Life"];
  
  [sessionsDict setObject:GSWIntToNSString(_sessionMovingAverageSampleCount)
                    forKey:@"Sample Size For Moving Avg."];
  
  // Average requests per session
  [sessionsDict setObject:[NSNumber numberWithDouble:_averageRequestsPerSession]
                    forKey:@"Avg. Transactions Per Session"];
  
  [sessionsDict setObject:[NSNumber numberWithDouble:_movingAverageRequestsPerSession]
                    forKey:@"Moving Avg. Transactions Per Session"];
  
  // Memory usage
  [sessionsDict setObject:[self _averageSessionMemory]
                    forKey:@"Avg. Memory Per Session"];
  
  [statDict setObject:sessionsDict forKey:@"Sessions"];
  
  // Memory
  [statDict setObject:[self _memoryUsage] forKey:@"Memory"];
  
  return statDict;
};

//--------------------------------------------------------------------
-(int)sessionMovingAverageSampleSize
{
  return _sessionMovingAverageSampleCount;
};

//--------------------------------------------------------------------
-(void)setSessionMovingAverageSampleSize:(int)aSize
{
  _sessionMovingAverageSampleCount=aSize;
};

//--------------------------------------------------------------------
-(int)transactionMovingAverageSampleSize
{
  return _transactionMovingAverageSampleCount;
};

//--------------------------------------------------------------------
-(void)setTransactionMovingAverageSampleSize:(int)aSize
{
  _transactionMovingAverageSampleCount=aSize;
};


//--------------------------------------------------------------------
-(void)_purgePathsStatistics
{
  SYNCHRONIZED(self) {
    NSUInteger n = 2;
    
    for(; [_pathsStatistics count] > 100; n++)
    {
      NSEnumerator   * pathsEnum = [_pathsStatistics keyEnumerator];
      NSEnumerator   * pathsToRemoveEnum = nil;
      NSMutableArray * pathsToRemove = [NSMutableArray array];
      NSString       * path = nil;
      
      while ((path = [pathsEnum nextObject])) 
      {
        // we have to store NSNumbers
        if ([[_pathsStatistics objectForKey:path] integerValue] < n) {          
          [pathsToRemove addObject:path];
        }
      }
      pathsToRemoveEnum = [pathsToRemove objectEnumerator];
      
      while ((path = [pathsToRemoveEnum nextObject])) {
        [_pathsStatistics removeObjectForKey:path];
      }
      
    }
  } END_SYNCHRONIZED;
}

//--------------------------------------------------------------------
-(void)_updatePathsStatisticsWithPaths:(id)paths
{
  NSEnumerator   * pathsEnum;
  NSString       * path = nil;
  
  [self _purgePathsStatistics];
  
  pathsEnum = [paths objectEnumerator];
  
  while ((path = [pathsEnum nextObject]))
  {
    NSNumber * count = [_pathsStatistics objectForKey:path];
    
    if (count) {
      NSInteger integerValue = [count integerValue] + 1;
      [_pathsStatistics setObject:[NSNumber numberWithInteger:integerValue]
                           forKey:path];
    } else {
      [_pathsStatistics setObject:[NSNumber numberWithInteger:1]
                           forKey:path];
    }
  }
  
}

//--------------------------------------------------------------------
-(void)_sessionTerminating:(GSWSession*)aSession
{
  int activeSessionsCount = 0;
  NSArray* statistics = nil;
  NSDate* sessionBirthDate = nil;
  NSTimeInterval sessionTimeOut = 0;
  int sessionRequestCounter = 0;
  
  activeSessionsCount = [[GSWApplication application] _activeSessionsCount];
  statistics = [aSession statistics];
  sessionBirthDate = [aSession _birthDate];
  sessionTimeOut = [aSession timeOut];
  sessionRequestCounter = [aSession _requestCounter];
  
  // Store last session statistics
  if (statistics) {
    _lastSessionStatistics = [statistics retain];
    _lastSessionStatisticsDate = [NSDate date];
  }
  
  // Update paths statistics
  [self _updatePathsStatisticsWithPaths:statistics];
  
  // Calculate session life
  NSTimeInterval sessionLife = [[NSDate date] timeIntervalSinceReferenceDate] - [sessionBirthDate timeIntervalSinceReferenceDate];
  if (sessionTimeOut > 0) {
    sessionLife = MIN(sessionLife, sessionTimeOut);
  }
  
  // Update averages
  int sessionCount = _sessionsCount - 1;
  if (sessionCount > 0) {
    _averageSessionLife = ((_averageSessionLife * sessionCount) + sessionLife) / (sessionCount + 1);
    _averageRequestsPerSession = ((_averageRequestsPerSession * sessionCount) + sessionRequestCounter) / (sessionCount + 1);
  } else {
    _averageSessionLife = sessionLife;
    _averageRequestsPerSession = sessionRequestCounter;
  }
  
  // Update moving average
  if (_sessionMovingAverageSampleCount > 0) {
    if (_movingAverageSessionsCount > 0) {
      _movingAverageSessionLife = ((_movingAverageSessionLife * (_movingAverageSessionsCount - 1)) + sessionLife) / (double)_movingAverageSessionsCount;
      _movingAverageRequestsPerSession = (((_movingAverageRequestsPerSession * (_movingAverageSessionsCount - 1)) + sessionRequestCounter) / (double)_movingAverageSessionsCount);
    } else {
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
               sessionTimeOut,
               sessionRequestCounter);
};

//--------------------------------------------------------------------
-(void)sessionTerminating:(GSWSession*)aSession
{
  [self lock];
  NS_DURING
    {
      [self _sessionTerminating:aSession];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];  
};

//--------------------------------------------------------------------
-(void)_applicationCreatedSession:(GSWSession*)aSession
{
  //OK
  int activeSessionsCount=0;
  [self lock];
  NS_DURING
    {
      activeSessionsCount=[[GSWApplication application] _activeSessionsCount];
      ASSIGN(_maxActiveSessionsDate,[NSDate date]);
      _maxActiveSessionsCount=max(activeSessionsCount,_maxActiveSessionsCount);
      _sessionsCount++; //ou activeSessionsCount
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
-(void)_applicationWillHandleRequest
{
  NSTimeInterval idleTimeInterval = 0;
  NSDate* currentDate=nil;
  
  currentDate=[NSDate date];

  _transactionsCount++;

  _lastWillHandleRequestTimeInterval = [currentDate timeIntervalSinceDate:_startDate];

  idleTimeInterval = _lastWillHandleRequestTimeInterval - _lastDidHandleRequestTimeInterval;
  _totalIdleTimeInterval += idleTimeInterval;
  if (_transactionMovingAverageSampleCount>0)
    {
      _movingAverageTransactionsCount++;
      _movingIdleTimeInterval += idleTimeInterval;
      if(_movingAverageTransactionsCount > _transactionMovingAverageSampleCount)
        {
          _movingIdleTimeInterval -= 
            _movingIdleTimeInterval / (double)_transactionMovingAverageSampleCount;
        };
    };
};

//--------------------------------------------------------------------
-(void)applicationWillHandleDirectActionRequest
{
  [self lock];
  NS_DURING
    {
      _directActionTransactionsCount++;
      [self _applicationWillHandleRequest];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
-(void)applicationWillHandleWebServiceRequest
{
  [self lock];
  NS_DURING
    {
      _webServiceTransactionsCount++;
      [self _applicationWillHandleRequest];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
-(void)applicationWillHandleComponentActionRequest
{
  [self lock];
  NS_DURING
    {
      _componentActionTransactionsCount++;
      [self _applicationWillHandleRequest];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};

-(void)_updateHandlerStatistics:(NSMutableDictionary*)statistics
                        withKey:(NSString*)aKey
           handlingTimeInterval:(NSTimeInterval)handlingTimeInterval
{
  if (aKey)
    {
      NSNumber* AvgRespTime=nil;
      NSNumber* MinRespTime=nil;
      NSNumber* MaxRespTime=nil;
      NSNumber* Served=nil;
      double AvgRespTimeValue=0;
      double MinRespTimeValue=0;
      double MaxRespTimeValue=0;
      int ServedValue=0;
      NSMutableDictionary* statsForKey=[statistics objectForKey:aKey];

      if (statsForKey)
        {
          AvgRespTime=[statsForKey objectForKey:@"Avg Resp. Time"];
          MinRespTime=[statsForKey objectForKey:@"Min Resp. Time"];
          MaxRespTime=[statsForKey objectForKey:@"Max Resp. Time"];
          Served=[statsForKey objectForKey:@"Served"];
          
          ServedValue=[Served intValue];
          if (MinRespTime)
            {
              MinRespTimeValue=[MinRespTime doubleValue];
              MinRespTimeValue=min(MinRespTimeValue,handlingTimeInterval);
            }
          else
            MinRespTimeValue=handlingTimeInterval;
          if (MaxRespTime)
            {
              MaxRespTimeValue=[MaxRespTime doubleValue];
                  MaxRespTimeValue=max(MaxRespTimeValue,handlingTimeInterval);
            }
          else
            MaxRespTimeValue=handlingTimeInterval;
          if (AvgRespTime)
            {
              AvgRespTimeValue=[AvgRespTime doubleValue];
              AvgRespTimeValue=((AvgRespTimeValue*ServedValue)+handlingTimeInterval)/(ServedValue+1);
            }
          else
            AvgRespTimeValue=handlingTimeInterval;
          ServedValue++;
        }
      else
        {
          statsForKey=(NSMutableDictionary*)[NSMutableDictionary dictionary];
          [statistics setObject:statsForKey
                      forKey:aKey];
          AvgRespTimeValue=handlingTimeInterval;
          MinRespTimeValue=handlingTimeInterval;
          MaxRespTimeValue=handlingTimeInterval;
          ServedValue=1;
        };
      AvgRespTime=[NSNumber numberWithDouble:AvgRespTimeValue];
      MinRespTime=[NSNumber numberWithDouble:MinRespTimeValue];
      MaxRespTime=[NSNumber numberWithDouble:MaxRespTimeValue];
      Served=GSWIntNumber(ServedValue);

      [statsForKey setObject:AvgRespTime
                   forKey:@"Avg Resp. Time"];
      [statsForKey setObject:MinRespTime
                   forKey:@"Min Resp. Time"];
      [statsForKey setObject:MaxRespTime
                   forKey:@"Max Resp. Time"];
      [statsForKey setObject:Served
                       forKey:@"Served"];
    };
};

//--------------------------------------------------------------------
-(NSTimeInterval)_applicationDidHandleRequest
{
  NSTimeInterval handlingTimeInterval=0;
  NSDate* currentDate=nil;

  currentDate=[NSDate date];

  _lastDidHandleRequestTimeInterval = [currentDate timeIntervalSinceDate:_startDate];
  handlingTimeInterval = _lastDidHandleRequestTimeInterval - _lastWillHandleRequestTimeInterval;

  _totalTransactionTimeInterval += handlingTimeInterval;
  if (_transactionMovingAverageSampleCount>0)
    {
      _movingTransactionTimeInterval += handlingTimeInterval;
      if (_movingAverageTransactionsCount>_transactionMovingAverageSampleCount)
        {
          _movingTransactionTimeInterval -= 
            _movingTransactionTimeInterval / (NSTimeInterval)_transactionMovingAverageSampleCount;
        };
    }
  return handlingTimeInterval;
};

//--------------------------------------------------------------------
-(void)_applicationDidHandleComponentActionRequest
{
  NSTimeInterval handlingTimeInterval=[self _applicationDidHandleRequest];
  _totalCATransactionTimeInterval += handlingTimeInterval;
  [self _updateHandlerStatistics:_pagesStatistics
        withKey:_currentPage
        handlingTimeInterval:handlingTimeInterval];
};

//--------------------------------------------------------------------
-(void)_applicationDidHandleDirectActionRequestWithActionNamed:(NSString*)actionName
{
  NSTimeInterval handlingTimeInterval=[self _applicationDidHandleRequest];
  _totalDATransactionTimeInterval += handlingTimeInterval;
  [self _updateHandlerStatistics:_directActionStatistics
        withKey:actionName
        handlingTimeInterval:handlingTimeInterval];
};

//--------------------------------------------------------------------
-(void)_applicationDidHandleWebServiceRequestWithActionNamed:(NSString*)actionName
{
  NSTimeInterval handlingTimeInterval=[self _applicationDidHandleRequest];
  _totalWSTransactionTimeInterval += handlingTimeInterval;
  [self _updateHandlerStatistics:_webServiceStatistics
        withKey:actionName
        handlingTimeInterval:handlingTimeInterval];
};

//--------------------------------------------------------------------
-(void)applicationDidHandleComponentActionRequestWithPageNamed:(NSString*)pageName
{
  [self lock];
  NS_DURING
    {
      [self _applicationDidHandleComponentActionRequest];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
-(void)applicationDidHandleDirectActionRequestWithActionNamed:(NSString*)actionName
{
  //OK
  [self lock];
  NS_DURING
    {
      [self _applicationDidHandleDirectActionRequestWithActionNamed:actionName];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};

//--------------------------------------------------------------------
-(void)applicationDidHandleWebServiceRequestWithActionNamed:(NSString*)actionName
{
  [self lock];
  NS_DURING
    {
      [self _applicationDidHandleWebServiceRequestWithActionNamed:actionName];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};



//--------------------------------------------------------------------
-(NSString*)descriptionForResponse:(GSWResponse*)aResponse
                         inContext:(GSWContext*)aContext
{
  //OK
  GSWComponent* page=nil;
  NSString* description=nil;
  [self lock];
  NS_DURING
    {
      page=[aContext page];
      description=[page descriptionForResponse:aResponse
                        inContext:aContext];
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
  return description;
};

//--------------------------------------------------------------------
-(void)recordStatisticsForResponse:(GSWResponse*)aResponse
                         inContext:(GSWContext*)aContext
{
  //OK
  GSWComponent* page=nil;
  NSString* pageName=nil;
  [self lock];
  NS_DURING
    {
      page=[aContext page];
      pageName=[page name];
      ASSIGN(_currentPage,pageName);
      //[self _memoryUsage];//TODO Delete because it's Just for Test !
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
};


//--------------------------------------------------------------------
-(void)logString:(id)aString
{
  [self notImplemented: _cmd];	//TODOFN
};

//--------------------------------------------------------------------
-(double)logFileRotationFrequencyInDays
{
  return _logRotation;
};

//--------------------------------------------------------------------
-(NSString*)logFile
{
  //OK
  NSString* logFile=nil;
  [self lock];
  NS_DURING
    {
      logFile=_logPath;
    }
  NS_HANDLER
    {
      //TODO
      [self unlock];
      [localException raise];
    }
  NS_ENDHANDLER;
  [self unlock];
  return logFile;
};

//--------------------------------------------------------------------
-(void) setLogFile:(NSString *)logFile rotationFrequencyInDays:(NSTimeInterval)rotationFrequency
{
  ASSIGN(_logPath,logFile);
  _logRotation=rotationFrequency;
}

//--------------------------------------------------------------------
+(NSString*)formatDescription:(NSString*)description
                  forResponse:(GSWResponse*)aResponse
                    inContext:(GSWContext*)aContext
{
  NSString* formattedDescr=nil;
//  public String formatDescription(String s, WOResponse woresponse, WOContext wocontext)
  if (description)
    {
      GSWRequest* request = [aContext request];
      NSString* remoteHost=nil;
      NSString* remoteUser=nil;
      NSString* requestMethod=nil;
      NSString* httpVersion=nil;
      if (request)
        {
          remoteHost=[request headerForKey:GSWHTTPHeader_RemoteHost[GSWebNamingConv]];
          if ([remoteHost length]==0)
            {
              remoteHost=[request headerForKey:GSWHTTPHeader_RemoteAddress[GSWebNamingConv]];
              if ([remoteHost length]==0)
                remoteHost=@"-";
            };
          remoteUser=[request headerForKey:GSWHTTPHeader_RemoteUser[GSWebNamingConv]];
          if ([remoteHost length]==0)
            {
              remoteUser=@"-";
            };
          requestMethod=[request method];
          httpVersion=[request httpVersion];
        }
      else
        {
          remoteHost=@"?";
          remoteUser=@"?";
          requestMethod=@"?";
          httpVersion=@"?";
        };
      description = [description stringByReplacingString:@" "
                                 withString:@"_"];
      formattedDescr=[NSString stringWithFormat:@"%@ - %@ [%@] \"%@ %@/%@ %@\" %u %u\n",
                               remoteHost,
                               remoteUser,
                               [NSDate date],
                               requestMethod,
                               [[GSWApplication application]name],
                               description,
                               httpVersion,
                               (unsigned int)[aResponse status],
                               (unsigned int)[aResponse _contentDataLength]];
    };
  return formattedDescr;
};


//--------------------------------------------------------------------
-(NSString*)_password
{
  return _password;
};

//--------------------------------------------------------------------
-(NSDictionary*)_pathsStatistics
{
  return _pathsStatistics;
};

//--------------------------------------------------------------------
-(NSDictionary*)_pagesStatistics
{
  return _pagesStatistics;
};

//--------------------------------------------------------------------
-(id)_lastSessionStatistics
{
  [self notImplemented: _cmd];	//TODOFN
  return nil;
};

//--------------------------------------------------------------------
-(NSDictionary*)_memoryUsage
{
  struct rusage rusage;
  memset(&rusage, 0, sizeof(rusage));
  
  getrusage(RUSAGE_SELF, &rusage);
  
  NSMutableDictionary *memory = [NSMutableDictionary dictionary];
  
  // Add RSS (Resident Set Size)
  [memory setObject:[NSNumber numberWithLong:rusage.ru_maxrss]
            forKey:@"Resident Set Size"];
  
  return memory;
}

//--------------------------------------------------------------------
-(NSDictionary*)_averageSessionMemory
{
  if (_sessionsCount == 0) {
    return [NSMutableDictionary dictionary];
  }
  
  struct rusage rusage;
  memset(&rusage, 0, sizeof(rusage));
  
  getrusage(RUSAGE_SELF, &rusage);
  
  NSUInteger memoryPerSession = rusage.ru_maxrss / _sessionsCount;
  
  NSMutableDictionary *avg = [NSMutableDictionary dictionary];
  [avg setObject:[NSNumber numberWithLong:memoryPerSession]
        forKey:@"Resident Set Size"];
  
  return avg;
}

//--------------------------------------------------------------------
-(double)_movingAverageSessionLife
{
  return _movingAverageSessionLife;
};

//--------------------------------------------------------------------
-(double)_averageSessionLife
{
  return _averageSessionLife;
};

//--------------------------------------------------------------------
-(float)_movingAverageRequestsPerSession
{
  return _movingAverageRequestsPerSession;
};

//--------------------------------------------------------------------
-(float)_averageRequestsPerSession
{
  return _averageRequestsPerSession;
};

//--------------------------------------------------------------------
-(NSDate*)_maxActiveSessionsDate
{
  return _maxActiveSessionsDate;
};

//--------------------------------------------------------------------
-(int)_maxActiveSessionsCount
{
  return _maxActiveSessionsCount;
};

//--------------------------------------------------------------------
-(int)_sessionsCount
{
  return _sessionsCount;
};

//--------------------------------------------------------------------
-(double)_movingAverageTransactionTime
{
  NSAssert(_movingAverageTransactionsCount!=0,@"movingAverageTransactionsCount==0");
  return _movingTransactionTimeInterval/_movingAverageTransactionsCount; //?
};

//--------------------------------------------------------------------
-(double)_movingAverageIdleTime
{
  NSAssert(_movingAverageTransactionsCount!=0,@"movingAverageTransactionsCount==0");
  return _movingIdleTimeInterval/_movingAverageTransactionsCount;//??
};

//--------------------------------------------------------------------
-(double)_averageCATransactionTime
{
  NSAssert(_movingAverageTransactionsCount!=0,@"movingAverageTransactionsCount==0");
  return _totalCATransactionTimeInterval/_movingAverageTransactionsCount; //??
};

//--------------------------------------------------------------------
-(double)_averageDATransactionTime
{
  NSAssert(_movingAverageTransactionsCount!=0,@"movingAverageTransactionsCount==0");
  return _totalDATransactionTimeInterval/_movingAverageTransactionsCount; //??
};

//--------------------------------------------------------------------
-(double)_averageTransactionTime
{
  NSAssert(_movingAverageTransactionsCount!=0,@"movingAverageTransactionsCount==0");
  return _totalTransactionTimeInterval/_movingAverageTransactionsCount; //?
};

//--------------------------------------------------------------------
-(double)_averageIdleTime
{
  NSAssert(_movingAverageTransactionsCount!=0,@"movingAverageTransactionsCount==0");
  return _totalIdleTimeInterval/_movingAverageTransactionsCount;//??
};

//--------------------------------------------------------------------
-(int)_directActionTransactionsCount
{
  return _directActionTransactionsCount;
};

//--------------------------------------------------------------------
-(int)_componentActionTransactionsCount
{
  return _componentActionTransactionsCount;
};

//--------------------------------------------------------------------
-(int)_transactionsCount
{
  return _transactionsCount;
};


//--------------------------------------------------------------------
-(BOOL)validateLogin:(id)aLogin
          forSession:(id)aSession
{
  [self notImplemented: _cmd];	//TODOFN
  return NO;
};

//--------------------------------------------------------------------
-(void)setPassword:(NSString*)aPassword
{
  ASSIGN(_password,aPassword);
};

//--------------------------------------------------------------------
-(BOOL)validateLogin:(id)aLogin
{
  [self notImplemented: _cmd];	//TODOFN
  return NO;
};

//--------------------------------------------------------------------
+(id)timeIntervalDescription:(double)aTimeInterval
{
  [self notImplemented: _cmd];	//TODOFN
  return nil;
};


//--------------------------------------------------------------------
@end
