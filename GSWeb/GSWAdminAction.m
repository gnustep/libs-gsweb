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
  
  // Parse JSON command from request body
  NSDictionary* commandDict=[self _commandFromRequest:request];
  
  if (!commandDict)
    {
      response=[self _errorResponse:@"Invalid command JSON in request"];
      return response;
    }
  
  // Get command and command arguments
  NSString* command=[commandDict objectForKey:@"command"];
  NSDictionary* commandParams=[commandDict objectForKey:@"commandInstance"];
  
  if (!command)
    {
      response=[self _errorResponse:@"Missing 'command' key in JSON"];
      return response;
    }
  
  if (!commandParams)
    {
      response=[self _errorResponse:@"Missing 'commandInstance' key in JSON"];
      return response;
    }
  
  // Get client dictionary from commandInstance
  NSDictionary* clientDict=[commandDict objectForKey:@"commandInstance"];
  
  if (!clientDict)
    {
      response=[self _errorResponse:@"Missing 'commandInstance' dict in JSON"];
      return response;
    }
  
  // Extract client arguments (name, port, host)
  NSString* clientName=[clientDict objectForKey:@"name"];
  NSString* clientPortString=[clientDict objectForKey:@"port"];
  NSString* clientHost=[clientDict objectForKey:@"host"];
  NSString* baseURL=[clientDict objectForKey:@"base"];
  
  // Default base URL if none provided
  if (!baseURL || [baseURL length]==0) {
    baseURL=@"/";
  }
  
  // Create client dictionary for sending back to client
  NSMutableDictionary* clientResponse=[NSMutableDictionary dictionary];
  
  // Set response keys
  [clientResponse setObject:clientName forKey:@"name"];
  [clientResponse setObject:clientPortString forKey:@"port"];
  [clientResponse setObject:clientHost forKey:@"host"];
  [clientResponse setObject:baseURL forKey:@"base"];
  
  // Handle the actual command
  if ([command isEqual:@"REFUSE"]) {
    // Set minimum active sessions count if provided
    NSNumber* minSessions = [clientDict objectForKey:@"minimumActiveSessionsCount"];
    if (minSessions) {
      [GSWApp setMinimumActiveSessionsCount:[minSessions intValue]];
    }
    [GSWApp refuseNewSessions:YES];
    
    NSMutableDictionary* successDict=[NSMutableDictionary dictionary];
    [successDict setObject:[NSNumber numberWithBool:YES] forKey:@"success"];
    [clientResponse setObject:successDict forKey:@"commandInstanceResponse"];
    
  } else if ([command isEqual:@"ACCEPT"]) {
    [GSWApp refuseNewSessions:NO];
    
    NSMutableDictionary* successDict=[NSMutableDictionary dictionary];
    [successDict setObject:[NSNumber numberWithBool:YES] forKey:@"success"];
    [clientResponse setObject:successDict forKey:@"commandInstanceResponse"];
    
  } else if ([command isEqual:@"TERMINATE"]) {
    [GSWApp _terminateFromMonitor];
    
    NSMutableDictionary* successDict=[NSMutableDictionary dictionary];
    [successDict setObject:[NSNumber numberWithBool:YES] forKey:@"success"];
    [clientResponse setObject:successDict forKey:@"commandInstanceResponse"];
    
  } else if ([command isEqual:@"STATISTICS"]) {
    // Return statistics
    NSDictionary* stats = [GSWApp statistics];
    [clientResponse setObject:stats forKey:@"queryInstanceResponse"];
    
  } else {
    // Unknown command
    NSMutableDictionary* errorDict=[NSMutableDictionary dictionary];
    [errorDict setObject:[NSNumber numberWithBool:NO] forKey:@"success"];
    [errorDict setObject:[NSString stringWithFormat:@"Invalid Command: %@", command] forKey:@"errorMessage"];
    [clientResponse setObject:errorDict forKey:@"commandInstanceResponse"];
  }
  
  // Create reply dictionary
  NSMutableDictionary* replyDict=[NSMutableDictionary dictionary];
  [replyDict setObject:clientResponse forKey:@"clientResponse"];
  
  // Create and return response object
  response=[self _replyWithJSON:replyDict];
  
  // Set appropriate status code based on command success
  if ([command isEqual:@"REFUSE"] || [command isEqual:@"ACCEPT"] || 
      [command isEqual:@"TERMINATE"] || [command isEqual:@"STATISTICS"]) {
    [response setStatus:200];
  } else {
    [response setStatus:400];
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
-(NSDictionary*)_commandFromRequest:(GSWRequest*)request
{
  NSData* body=[request content];
  NSDictionary* dict=nil;
  
  if (body) {
    dict=[NSJSONSerialization JSONObjectWithData:body
                                         options:0
                                           error:nil];
  }
  
  return dict;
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
