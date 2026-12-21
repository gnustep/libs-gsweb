/** GSWLifebeatThread.m - <title>GSWeb: Class GSWLifebeatThread</title>

   Copyright (C) 2003 Free Software Foundation, Inc.
   
   Written by:	Manuel Guesdon <mguesdon@orange-concept.com>
   Date:        Jul 2003

   $Revision$
   $Date$
   $Id$
   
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

#include <unistd.h>
#include "GSWeb.h"
#include "GSWLifebeatThread.h"

@implementation GSWLifebeatThread

+(GSWLifebeatThread*)lifebeatThreadWithApplication:(GSWApplication*)application
{
  return [[[self alloc] initWithApplication:application] autorelease];
}

-(id)init
{

  if ((self=[super init]))
    {
      ASSIGN(_creationDate,[NSDate date]);
      _requestNamingConv=GSWebNamingConv;//GSWNAMES_INDEX or WONAMES_INDEX
    }
  return self;
}

-(id)initWithApplication:(GSWApplication*)application
{
  if ((self=[self init]))
    {
    
      _application=application; //don't retain
    }
  return self;
}

-(void)dealloc
{

  DESTROY(_creationDate);
  [super dealloc];
}

-(NSAutoreleasePool*)pool
{
  return _pool;
}

-(void)setPool:(NSAutoreleasePool*)pool
   destroyLast:(BOOL)destroy
{
  if (destroy)
    {
      DESTROY(_pool);
    };
  _pool=pool;
}

-(void)sendMessage:(NSString*)message
{
  // Use the URL string directly
  // Use NSURLRequest to send the HTTP request
  NSURL *url = [NSURL URLWithString:message];

  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];

  [request setHTTPMethod:@"GET"];
  NSURLResponse *response = nil;
  NSError *error = nil;
  [NSURLConnection sendSynchronousRequest:request
                        returningResponse:&response
                                    error:&error];

  if (error != nil) {
    NSLog(@"GSWLifebeatThread: error: %@", error);
    NSLog(@"GSWLifebeatThread: error description: %@", [error localizedDescription]);
  }
}

//--------------------------------------------------------------------
-(void)sendWillStop
{
  NSString *message = [NSString stringWithFormat:@"http://%@:%d/gswtaskd.gswa/lb/applicationName=%@&applicationHost=%@&applicationPort=%d&message=willStop",
                        _lifebeatHost, _lifebeatPort, _appName, _appHost, _appPort];
  [self sendMessage:message];
}

//--------------------------------------------------------------------
-(void)sendWillCrash
{
  NSString *message = [NSString stringWithFormat:@"http://%@:%d/gswtaskd.gswa/lb/applicationName=%@&applicationHost=%@&applicationPort=%d&message=willCrash",
                        _lifebeatHost, _lifebeatPort, _appName, _appHost, _appPort];
  [self sendMessage:message];
}

//--------------------------------------------------------------------
-(void)run:(id)nothing
{
  _pool=[NSAutoreleasePool new];

  // Get configuration from the application
  NSString *appName = [_application name];

  NSString *appHost = [[_application class] host];

  int appPort = [[_application class] intPort];
  NSString *lifebeatHost = [[_application class] lifebeatDestinationHost];
  int lifebeatPort = [[_application class] lifebeatDestinationPort];
  NSTimeInterval interval = [[_application class] lifebeatInterval];
  
  if (interval < 1) {
    interval = 30; //30s default
  }

  // Build the base URL
  NSString *baseURL = [NSString stringWithFormat:@"http://%@:%d/gswtaskd.gswa/lb/applicationName=%@&applicationHost=%@&applicationPort=%d&",
                            lifebeatHost,
                            lifebeatPort,
                            appName,
                            appHost,
                            appPort];

  // Build the messages
  NSDictionary *messages = [NSDictionary dictionaryWithObjectsAndKeys:
                                   [NSString stringWithFormat:@"%@message=hasStarted",baseURL],
                                 @"hasStarted",
                                   [NSString stringWithFormat:@"%@message=lifebeat",baseURL],
                                 @"lifebeat",
                                   [NSString stringWithFormat:@"%@message=willStop",baseURL],
                                 @"willStop",
                                   [NSString stringWithFormat:@"%@message=willCrash",baseURL],
                                 @"willCrash",
                                   nil];

  [self sendMessage:[messages objectForKey:@"hasStarted"]];
  NSTimeIntervalSleep(interval);

  while(YES)
    {
      [self sendMessage:[messages objectForKey:@"lifebeat"]];
      NSTimeIntervalSleep(interval);
    }
}

-(void)threadExited
{
  [self setPool:nil
        destroyLast:YES];
}

-(void)writeData:(NSData*)data toHandle:(NSFileHandle*)handle
{
  if (data) {
    [data retain];
    [handle writeData:data];
    [data release];
  }
}

-(NSData*)readHeaderFromHandle:(NSFileHandle*)handle
{
  // TODO: implement proper header reading
  return nil;
}

//--------------------------------------------------------------------
-(void)writeHeader:(NSData*)header toHandle:(NSFileHandle*)handle
{
  // TODO: implement proper header writing
}

//--------------------------------------------------------------------
-(NSString*)reason
{
  return @"Unknown error";
}

@end
