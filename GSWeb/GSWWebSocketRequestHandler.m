/** GSWWebSocketRequestHandler.m - <title>GSWeb: Class GSWWebSocketRequestHandler</title>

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

#include "config.h"

#include "GSWeb.h"

#import "GSWWebSocketRequestHandler.h"
#import "GSWWebSocketEndpoint.h"
#import "GSWWebSocketManager.h"
#import "GSWWebSocketConnection.h"
#import "GSWWebSocketFrameCodec.h"
#import "GSWHTTPIO.h"
#import "GSWRequest.h"
#import "GSWResponse.h"
#import "GSWApplication.h"
#import "GSWApplication+Defaults.h"
#import "GSWConstants.h"

//====================================================================
@implementation GSWWebSocketRequestHandler

//--------------------------------------------------------------------
+(id)handler
{
  return [[[self alloc] init] autorelease];
}

//--------------------------------------------------------------------
-(id)init
{
  if ((self=[super init]))
    {
      _failureStatus=0;
    };
  return self;
};

//--------------------------------------------------------------------
-(NSString*)endpointClassNameForRequest:(GSWRequest*)aRequest
{
  NSArray* pathArray;
  NSString* className;

  /* The request path after /ws/ resolves to an endpoint class.
   * Same logic as direct actions: /ws/Chat -> Chat,
   * /ws/Chat/room -> Chat (the extra parts are for the endpoint to parse). */
  pathArray=[aRequest requestHandlerPathArray];
  if ([pathArray count]==0)
    {
      return nil;
    }

  className=[pathArray objectAtIndex:0];
  return className;
}

//--------------------------------------------------------------------
-(BOOL)upgradeRequest:(GSWRequest*)request onHandle:(NSFileHandle*)handle
{
  GSWWebSocketManager* manager;
  NSString* endpointClassName;
  Class endpointClass;
  id endpoint;
  NSString* upgradeHeader;
  NSString* keyHeader;
  NSString* versionHeader;
  NSString* originHeader;
  NSString* allowedOrigins;
  NSString* acceptKey;
  NSString* subprotocol;
  GSWWebSocketFrameCodec* codec;
  BOOL shouldAccept;

  /* 1. Guard: the app must have a manager (multi-thread mode) */
  manager=(GSWWebSocketManager*)[GSWApp webSocketManager];
  if (manager==nil || ![manager isRunning])
    {
      NSLog(@"%s -- WebSocket manager not available (single-thread mode?)",
            __PRETTY_FUNCTION__);
      _failureStatus=503; /* Service Unavailable */
      return NO;
    }

  /* 2. Check Upgrade: websocket header */
  upgradeHeader=[request headerForKey:GSWHTTPHeader_Upgrade];
  if (upgradeHeader==nil ||
      [upgradeHeader caseInsensitiveCompare:@"websocket"]!=NSOrderedSame)
    {
      NSLog(@"%s -- Missing or invalid Upgrade header", __PRETTY_FUNCTION__);
      _failureStatus=426; /* Upgrade Required */
      return NO;
    }

  /* 3. Check Sec-WebSocket-Key header */
  keyHeader=[request headerForKey:GSWHTTPHeader_WebSocketKey];
  if (keyHeader==nil || [keyHeader length]==0)
    {
      NSLog(@"%s -- Missing Sec-WebSocket-Key header", __PRETTY_FUNCTION__);
      _failureStatus=400; /* Bad Request */
      return NO;
    }

  /* 4. Check Sec-WebSocket-Version header (must be 13) */
  versionHeader=[request headerForKey:GSWHTTPHeader_WebSocketVersion];
  if (versionHeader==nil || ![versionHeader isEqualToString:@"13"])
    {
      NSLog(@"%s -- Unsupported WebSocket version: %@",
            __PRETTY_FUNCTION__, versionHeader);
      _failureStatus=400;
      return NO;
    }

  /* 5. Check Origin policy (§7) */
  originHeader=[request origin];
  allowedOrigins=[GSWApplication webSocketAllowedOrigins];
  if (allowedOrigins!=nil && [allowedOrigins length]>0)
    {
      /* Parse comma-separated list of allowed origins */
        NSArray* origins=[allowedOrigins componentsSeparatedByString:@","];
        BOOL allowed=NO;
        NSEnumerator* e;
        NSString* allowedOrigin;

        if (originHeader==nil)
          {
            /* No Origin header: only allow if explicitly configured */
            NSLog(@"%s -- Missing Origin header", __PRETTY_FUNCTION__);
            _failureStatus=403; /* Forbidden */
            return NO;
          }

        e=[origins objectEnumerator];
        while ((allowedOrigin=[e nextObject])!=nil && !allowed)
          {
            allowedOrigin=[allowedOrigin stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceCharacterSet]];
            if ([originHeader isEqualToString:allowedOrigin])
              {
                allowed=YES;
              }
          }

        if (!allowed)
          {
            NSLog(@"%s -- Origin %@ not in allowed list",
                  __PRETTY_FUNCTION__, originHeader);
            _failureStatus=403;
            return NO;
          }
    }
  else
    {
      /* Default policy: compare against publicHost */
      NSString* publicHost=[request publicHost];
      if (originHeader!=nil && publicHost!=nil)
        {
          /* Extract host from origin (scheme://host[:port]) */
          NSRange schemeRange=[originHeader rangeOfString:@"://"];
          if (schemeRange.location != NSNotFound)
            {
              NSString* originHost=[originHeader substringFromIndex:
                                    schemeRange.location+schemeRange.length];
              NSRange slashRange=[originHost rangeOfString:@"/"];
              if (slashRange.location != NSNotFound)
                {
                  originHost=[originHost substringToIndex:slashRange.location];
                }

              /* Compare against publicHost (may include port) */
              if (![originHost isEqualToString:publicHost])
                {
                  NSLog(@"%s -- Origin host %@ doesn't match public host %@",
                        __PRETTY_FUNCTION__, originHost, publicHost);
                  _failureStatus=403;
                  return NO;
                }
            }
        }
    }

  /* 6. Resolve endpoint class */
  endpointClassName=[self endpointClassNameForRequest:request];
  if (endpointClassName==nil)
    {
      NSLog(@"%s -- Could not determine endpoint class from path",
            __PRETTY_FUNCTION__);
      _failureStatus=404; /* Not Found */
      return NO;
    }

  endpointClass=NSClassFromString(endpointClassName);
  if (endpointClass==Nil)
    {
      NSLog(@"%s -- Endpoint class %@ not found",
            __PRETTY_FUNCTION__, endpointClassName);
      _failureStatus=404;
      return NO;
    }

  /* 7. Instantiate endpoint (per-connection) */
  endpoint=[[endpointClass alloc] init];
  if (endpoint==nil)
    {
      NSLog(@"%s -- Failed to instantiate endpoint %@",
            __PRETTY_FUNCTION__, endpointClassName);
      _failureStatus=500; /* Internal Server Error */
      return NO;
    }

  /* 8. Call webSocketShouldAccept: if implemented */
  shouldAccept=YES;
  if ([endpoint respondsToSelector:@selector(webSocketShouldAccept:)])
    {
      shouldAccept=[(id<GSWWebSocketEndpoint>)endpoint webSocketShouldAccept:request];
    }

  if (!shouldAccept)
    {
      NSLog(@"%s -- Endpoint rejected connection", __PRETTY_FUNCTION__);
      [endpoint release];
      _failureStatus=403; /* Forbidden */
      return NO;
    }

  /* 9. Compute Sec-WebSocket-Accept (SHA1 + base64) */
  codec=[[GSWWebSocketFrameCodec alloc] init];
  acceptKey=[codec _wsAcceptKeyForClientKey:keyHeader];
  [codec release];

  if (acceptKey==nil)
    {
      NSLog(@"%s -- Failed to compute accept key", __PRETTY_FUNCTION__);
      [endpoint release];
      _failureStatus=500;
      return NO;
    }

  /* 10. Negotiate subprotocol (if requested) */
  subprotocol=nil;
  {
    NSString* requested=[request headerForKey:GSWHTTPHeader_WebSocketProtocol];
    if (requested!=nil && [requested length]>0)
      {
        /* For now, just echo the first requested protocol.
         * Endpoints can override this by implementing a negotiation method. */
        NSArray* protocols=[requested componentsSeparatedByString:@","];
        if ([protocols count]>0)
          {
            subprotocol=[[protocols objectAtIndex:0]
                         stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceCharacterSet]];
          }
      }
  }

  /* 11. Send 101 Switching Protocols */
  if (![GSWHTTPIO sendUpgradeResponseToHandle:handle
                                     request:request
                                  acceptKey:acceptKey
                               subprotocol:subprotocol])
    {
      NSLog(@"%s -- Failed to send 101 response", __PRETTY_FUNCTION__);
      [endpoint release];
      _failureStatus=500;
      return NO;
    }

  /* 12. Hand off to manager */
  {
    GSWWebSocketConnection* connection;
    connection=[manager acceptConnectionWithHandle:handle
                                          request:request
                                         endpoint:endpoint];
    if (connection==nil)
      {
        NSLog(@"%s -- Manager refused connection (limit reached?)",
              __PRETTY_FUNCTION__);
        [endpoint release];
        _failureStatus=503; /* Service Unavailable (connection cap) */
        return NO;
      }
  }

  [endpoint release]; /* Manager retains endpoint via connection */
  return YES; /* Manager owns the socket now */
}

//--------------------------------------------------------------------
-(GSWResponse*)handleRequest:(GSWRequest*)aRequest
{
  /* Reached when upgradeRequest:onHandle: returned NO (the worker falls
   * through to the normal dispatch path), or when a ws URL arrives with no
   * Upgrade header at all. Reply with the status recorded by the failing
   * check (plan §4.5), defaulting to 426 Upgrade Required. */
  GSWContext* context;
  GSWResponse* response;
  int status;
  NSString* message;

  status=_failureStatus;
  _failureStatus=0; /* consume it */

  switch (status)
    {
    case 400:
      message=@"400 Bad Request - malformed WebSocket handshake.";
      break;
    case 403:
      message=@"403 Forbidden - WebSocket handshake rejected by "
        "origin policy or endpoint.";
      break;
    case 404:
      message=@"404 Not Found - unknown WebSocket endpoint class.";
      break;
    case 500:
      message=@"500 Internal Server Error - WebSocket handshake failed.";
      break;
    case 503:
      message=@"503 Service Unavailable - WebSocket service not "
        "available (disabled, single-thread mode, or connection limit "
        "reached).";
      break;
    default:
      status=426;
      message=@"426 Upgrade Required - WebSocket connections must use "
        "the Upgrade: websocket header.";
      break;
    }

  context=[aRequest _context];
  response=[GSWResponse responseWithMessage:message
                                 inContext:context
                                forRequest:aRequest];
  if (response!=nil)
    {
      [response setStatus:status];
    }
  return response;
}

@end
