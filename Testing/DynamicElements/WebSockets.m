/** WebSockets.m - <title>GSWeb Testing: Class WebSockets</title>

    Copyright (C) 2026 Free Software Foundation, Inc.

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

#include <WebObjects/WebObjects.h>
#import "WebSockets.h"

/**
 * WebSocket support configuration.
 */

@interface WOApplication (WebSocketConfig)
+(BOOL)isWebSocketEnabled;
+(void)setWebSocketEnabled:(BOOL)flag;
+(int)webSocketMaxConnections;
+(void)setWebSocketMaxConnections:(int)count;
+(NSUInteger)webSocketMaxMessageSize;
+(void)setWebSocketMaxMessageSize:(NSUInteger)size;
+(NSUInteger)webSocketSendQueueMaxBytes;
+(void)setWebSocketSendQueueMaxBytes:(NSUInteger)bytes;
+(NSUInteger)webSocketSendQueueMaxMessages;
+(void)setWebSocketSendQueueMaxMessages:(NSUInteger)count;
+(NSTimeInterval)webSocketPingInterval;
+(void)setWebSocketPingInterval:(NSTimeInterval)interval;
+(NSTimeInterval)webSocketPongTimeout;
+(void)setWebSocketPongTimeout:(NSTimeInterval)timeout;
+(NSTimeInterval)webSocketIdleTimeout;
+(void)setWebSocketIdleTimeout:(NSTimeInterval)timeout;
+(NSTimeInterval)webSocketMaxLifetime;
+(void)setWebSocketMaxLifetime:(NSTimeInterval)lifetime;
+(NSString*)webSocketAllowedOrigins;
+(void)setWebSocketAllowedOrigins:(NSString*)origins;
+(NSString*)webSocketBusClassName;
+(void)setWebSocketBusClassName:(NSString*)name;
+(NSString*)webSocketRequestHandlerKey;
+(void)setWebSocketRequestHandlerKey:(NSString*)aKey;

@end

@implementation WebSockets

-(NSString*)multiThreadStatus
{
  if ([self isMultiThreaded])
    return @"YES - multi-threaded";
  else
    return @"NO - single-threaded (WebSocket requires multi-thread mode)";
}

-(BOOL)isMultiThreaded
{
  return [GSWApp adaptorsDispatchRequestsConcurrently];
}

-(BOOL)isWebSocketEnabled
{
  return [[WOApp class] isWebSocketEnabled];
}

-(NSString*)webSocketBasePath
{
  /* Returns the application base path (e.g. "/WebObjects/DynamicElements.woa/")
     so the browser can construct the correct WebSocket URL regardless of the
     application number, session, or version path components. */
  WORequest* request=[[self context] request];
  if (request) {
    NSString* prefix=[request adaptorPrefix];
    NSString* appName=[request applicationName];
    if (prefix && appName) {
      int appNum=[request applicationNumber];
      return [NSString stringWithFormat:@"%@/%@.woa/%d/", prefix, appName, appNum];
    }
  }
  /* Fallback */
  return @"/";
}

-(id)reduceIdleTimeout
{
  GSWWebSocketManager* manager=[[WOApplication application] webSocketManager];
  [manager setIdleTimeout:10.0];
  return nil; /* stay on the page */
}

@end
