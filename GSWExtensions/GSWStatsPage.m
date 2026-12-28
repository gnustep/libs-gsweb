/** GSWStatsPage.m - <title>GSWeb: Class GSWStatsPage</title>

   Copyright (C) 1999-2026 Free Software Foundation, Inc.
   
   Written by:	Manuel Guesdon <mguesdon@orange-concept.com>
   Date: 	Apr 1999
   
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
**/

#include "config.h"

#include "GSWExtWOCompatibility.h"
#include "GSWStatsPage.h"

//===================================================================================
@implementation GSWStatsPage
-(id)submit
{
  GSWStatisticsStore* statisticsStore = [[self application] statisticsStore];
  if (statisticsStore)
    {
      //[_statisticsStore validateLogin:password];
      [[self session] _allowToViewStatistics];
    };
  return self;
};

-(id)host
{
  return [[NSHost currentHost] name];
}

- (void) awake
{
    [self _initIvars];
/*
  NSString* tmpKey;
  NSString* tmpItem;

  NSDictionary* detailsDict;
  NSDictionary* pagesDict;
  NSDictionary* directActionsDict;
  NSDictionary* sessionMemoryDict;
  NSDictionary* transactions;
  NSDictionary* statsDict;
  NSDictionary* memoryDict;
  NSArray* sessionStats;
  NSMutableDictionary* sessionsDict;
  NSNumber* maxPageCount;
  NSNumber* maxActionCount;
  NSDate* maxSessionsDate;
  NSString* userName;
  NSString* password;

*/
/*
 NSLog(@"detailsDict");
NSLog([_detailsDict description]);
NSLog(@"pagesDict");
NSLog([_pagesDict description]);
NSLog(@"directActionsDict");
NSLog([_directActionsDict description]);
NSLog(@"sessionMemoryDict");
NSLog([_sessionMemoryDict description]);

NSLog(@"transactions");
NSLog(_transactions);
NSLog(@"statsDict");
NSLog(_statsDict);
NSLog(@"memoryDict");
NSLog(_memoryDict);
NSLog(@"sessionStats");
NSLog(_sessionStats);
NSLog(@"sessionsDict");
NSLog(_sessionsDict);
*/
    NSLog(@"_statsDict: %@",_statsDict);
    [self _logClasses:_statsDict withPrefix:@"statsDict"];
}

- (void)_logClasses:(id)obj withPrefix:(NSString *)prefix
{
    if ([obj isKindOfClass:[NSDictionary class]])
    {
        for (NSString *key in obj)
            [self _logClasses:[obj objectForKey:key]
                    withPrefix:[NSString stringWithFormat:@"%@[%@]", prefix, key]];
    }
    else if ([obj isKindOfClass:[NSArray class]])
    {
        NSUInteger i = 0;
        for (id item in obj)
            [self _logClasses:item
                    withPrefix:[NSString stringWithFormat:@"%@[%lu]", prefix, (unsigned long)i++]];
    }
    else
    {
        NSLog(@"%@ = %@ (%@)", prefix, obj, [obj class]);
    }
}

-(id)instance
{
  id instance=nil;
  NSArray* commandLineArguments = [[NSProcessInfo processInfo] arguments];
  NSUInteger i=0;
  i = [commandLineArguments indexOfObject:@"-n"];
  if (i!=NSNotFound && ([commandLineArguments count] > i + 1))
	instance=[commandLineArguments objectAtIndex:i+1];
  return instance;
};

-(NSNumber*)_maxServedForDictionary:(NSDictionary*)aDictionary
{
  int maxServedCount = 0;
  int tmpCount=0;
  NSDictionary* page = nil;
  NSEnumerator* anEnum = [aDictionary objectEnumerator];
  while ((page = [anEnum nextObject]))
    {
      tmpCount = [[page objectForKey:GSWStatisticsKeyServed] intValue];
      maxServedCount = max(maxServedCount,tmpCount);
    };
  return [NSNumber numberWithInt:maxServedCount];
};

-(id)_initIvars
{
  _statsDict = [[self application] statistics];
  _pagesDict = [_statsDict objectForKey:GSWStatisticsKeyPages];
  _directActionsDict = [_statsDict objectForKey:GSWStatisticsKeyDirectActions];
  _detailsDict = [_statsDict objectForKey:GSWStatisticsKeyDetails];
  _transactions = [_statsDict objectForKey:GSWStatisticsKeyTransactions];
  _memoryDict = [_statsDict objectForKey:GSWStatisticsKeyMemory];
  _sessionsDict = [[[NSMutableDictionary alloc] initWithDictionary:
                                                  [_statsDict objectForKey:GSWStatisticsKeySessions]]
				   autorelease];
  _sessionMemoryDict = [_sessionsDict objectForKey:GSWStatisticsKeyAvgMemoryPerSession];
  [_sessionsDict removeObjectForKey:GSWStatisticsKeyAvgMemoryPerSession];
  
  _sessionStats = [_sessionsDict objectForKey:GSWStatisticsKeyLastSessionStatistics];
  [_sessionsDict removeObjectForKey:GSWStatisticsKeyLastSessionStatistics];
  
  _maxSessionsDate = [_sessionsDict objectForKey:GSWStatisticsKeyPeakActiveSessionsDate];
  [_sessionsDict removeObjectForKey:GSWStatisticsKeyPeakActiveSessionsDate];
  
  _maxPageCount = 0;
  _maxActionCount = 0;
  
  _maxPageCount = [self _maxServedForDictionary:_pagesDict];
  _maxActionCount = [self _maxServedForDictionary:_directActionsDict];
  return nil; //??? //TODO
};

-(void)appendToResponse:(GSWResponse*)aResponse
              inContext:(GSWContext*)aContext
{
  [super appendToResponse:aResponse
         inContext:aContext];
};


-(void)setDetailPercent:(NSNumber*)aValue
{
}

-(NSNumber*)detailPercent
{
  int detailPercent=0;
  id aTransactionsCount = [_transactions objectForKey:GSWStatisticsKeyTransactions];
  int aDetailCount = [[self detailCount] intValue];
  if (aTransactionsCount > 0)
	  detailPercent=(aDetailCount / [aTransactionsCount intValue]) * 100;
  return [NSNumber numberWithInt:detailPercent];
};

-(id)runningTime
{
  NSTimeInterval aRunningTime = (-1.0 * [[_statsDict objectForKey:GSWStatisticsKeyStartedAt] timeIntervalSinceNow]);
  NSString* aRunningTimeString = [self _timeIntervalDescription:aRunningTime];
  return aRunningTimeString;
}

-(id)detailCount
{
  return [_detailsDict objectForKey:_tmpKey];
}

- (NSString *)_timeIntervalDescription:(NSTimeInterval)aTimeInterval
{
    long timeInterval = (long)aTimeInterval;

    long days = timeInterval / (60 * 60 * 24);
    timeInterval -= days * (60 * 60 * 24);

    long hours = timeInterval / (60 * 60);
    timeInterval -= hours * (60 * 60);

    long minutes = timeInterval / 60;
    timeInterval -= minutes * 60;

    long seconds = timeInterval;

    return [NSString stringWithFormat:@"%ld days, %ld hours, %ld minutes, %ld seconds",
            days, hours, minutes, seconds];
}
@end
