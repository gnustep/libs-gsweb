/** GSWAdminAction.m - <title>GSWeb: Class GSWAdminAction</title>

   Copyright (C) 2026 Free Software Foundation, Inc.
   
   Written by:	David Wetzel <dave@turbocat.de>
   Date: 	Dec 2026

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
#include "GSWAdminAction.h"

//====================================================================
@implementation GSWAdminAction

//--------------------------------------------------------------------
-(id<GSWActionResults>)pingAction
{
  GSWRequest* request=nil;
  GSWResponse* response=nil;
  
  request=[self request];
  
  // Security check: only allow local requests
  if (![self _isLocalRequest:request])
    {
      response=[self _errorResponse:@"Unauthorized: local requests only"];
      [response setStatus:403];

      return response;
    }
  
  response = [[GSWResponse alloc] init];
  [response appendContentString:@"ALIVE"];
  [response setHeader:@"text/plain"
               forKey:@"Content-Type"];
  return [response autorelease];
}

//--------------------------------------------------------------------
-(id<GSWActionResults>)instanceRequestAction
{
  GSWRequest* request=nil;
  GSWResponse* response=nil;
  
  request=[self request];
  
  // Security check: only allow local requests
  if (![self _isLocalRequest:request])
    {
      response=[self _errorResponse:@"Unauthorized: local requests only"];
      [response setStatus:403];

      return response;
    }
  
  // Extract command from query string
  NSString* command=[request stringFormValueForKey:@"command"];
  
  // Fallback to URL path
  if (!command || [command length]==0)
    {
      NSString* path=[request uri];
      NSArray* components=[path componentsSeparatedByString:@"/"];
      if ([components count] >= 3)
        {
          command=components[2];
        }
    }
  
  if (!command || [command length]==0)
    {
      response=[self _errorResponse:@"Missing command parameter"];
      return response;
    }
  
  command=[command lowercaseString];
  
  // Handle commands
  if ([command isEqual:@"accept"])
    {
      [GSWApp refuseNewSessions:NO];
      
      NSMutableDictionary* successDict=[NSMutableDictionary dictionary];
      [successDict setObject:[NSNumber numberWithBool:YES] forKey:@"success"];
      
      NSMutableDictionary* replyDict=[NSMutableDictionary dictionary];
      [replyDict setObject:successDict forKey:@"commandInstanceResponse"];
      
      response=[self _replyWithJSON:replyDict];
    }
  else if ([command isEqual:@"refuse"])
    {
      [GSWApp refuseNewSessions:YES];
      
      NSMutableDictionary* successDict=[NSMutableDictionary dictionary];
      [successDict setObject:[NSNumber numberWithBool:YES] forKey:@"success"];
      
      NSMutableDictionary* replyDict=[NSMutableDictionary dictionary];
      [replyDict setObject:successDict forKey:@"commandInstanceResponse"];
      
      response=[self _replyWithJSON:replyDict];
    }
  else if ([command isEqual:@"terminate"])
    {
      [GSWApp _terminateFromMonitor];
      
      NSMutableDictionary* successDict=[NSMutableDictionary dictionary];
      [successDict setObject:[NSNumber numberWithBool:YES] forKey:@"success"];
      
      NSMutableDictionary* replyDict=[NSMutableDictionary dictionary];
      [replyDict setObject:successDict forKey:@"commandInstanceResponse"];
      
      response=[self _replyWithJSON:replyDict];
    }
  else if ([command isEqual:@"statistics"])
    {
      // Return statistics
      NSDictionary* stats = [GSWApp statistics];
      
      // Convert NSDate objects to ISO8601 strings for JSON serialization
      NSMutableDictionary* statsDict=[NSMutableDictionary dictionary];
      for (NSString* key in [stats keyEnumerator]) {
        id value=[stats objectForKey:key];
        if ([value isKindOfClass:[NSDate class]]) {
          NSDateFormatter* dateFormat=[[NSDateFormatter alloc] init];
          [dateFormat setTimeZone:[NSTimeZone timeZoneWithName:@"GMT"]];
          [dateFormat setDateFormat:@"yyyy'-'MM'-'dd'T'HH':'mm':'ss'Z'"];
          NSString* dateStr=[dateFormat stringFromDate:value];
          [dateFormat release];
          [statsDict setObject:dateStr forKey:key];
        } else {
          [statsDict setObject:value forKey:key];
        }
      }
      
      NSMutableDictionary* replyDict=[NSMutableDictionary dictionary];
      [replyDict setObject:statsDict forKey:@"queryInstanceResponse"];
      
      response=[self _replyWithJSON:replyDict];
    }
  else
    {
      response=[self _errorResponse:@"Invalid command"];
    }
  
  return response;
}

//--------------------------------------------------------------------
-(BOOL)_isLocalRequest:(GSWRequest*)request
{
  NSString* host=[request _originatingAddress];
  BOOL isLocal=NO;
  
  // Check for remote_addr header (set by Apache when using mod_python or similar)
  NSString* remoteAddr=[request headerForKey:@"remote_addr"];
  
  if ([host length]>0) {
    if ([host isEqual:@"localhost"] ||
        [host isEqual:@"127.0.0.1"]) {
      isLocal=YES;
    }
  }
  
  // If remote_addr header is present, it indicates the request came through a proxy
  // and the true client IP is in that header, not the connecting IP
  if (remoteAddr && [remoteAddr length]>0) {
    isLocal=NO;
  }
  
  return isLocal;
}

//--------------------------------------------------------------------
-(GSWResponse*)_replyWithJSON:(NSDictionary*)dict
{
  GSWResponse* response=nil;
  NSData* jsonData=nil;
  NSString* jsonStr=nil;
  
  jsonData=[NSJSONSerialization dataWithJSONObject:dict
                                           options:0
                                             error:nil];
  jsonStr=[[NSString alloc] initWithData:jsonData
                               encoding:NSUTF8StringEncoding];
  
  response=[[[GSWResponse alloc] init] autorelease];
  [response appendContentString:jsonStr];
  [response setHeader:@"application/json"
               forKey:@"Content-Type"];
  [response setHeader:[NSString stringWithFormat:@"%lu",[[response content]length]]
               forKey:@"Content-Length"];
  [response setHeader:@"no-cache"
               forKey:@"Cache-Control"];
  [response setStatus:200];
  [response setHeader:@"Mon, 01 Jan 2001 00:00:00 GMT"
               forKey:@"Expires"];
  
  return response;
}

//--------------------------------------------------------------------
-(GSWResponse*)_errorResponse:(NSString*)errorMessage
{
    NSMutableDictionary* errorDict=[NSMutableDictionary dictionary];
    [errorDict setObject:errorMessage forKey:@"errorMessage"];
    GSWResponse* response = [self _replyWithJSON:errorDict];
    [response setStatus:400];
    return response;
}

@end
