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

//====================================================================
@implementation GSWLifebeatThread

+(GSWLifebeatThread*)lifebeatThreadWithApplication:(GSWApplication*)application
{
  NSLog(@"GSWLifebeatThread: +lifebeatThreadWithApplication: %@", application);
  return [[[self alloc] initWithApplication:application] autorelease];
}

//--------------------------------------------------------------------
-(id)init
{
  NSLog(@"GSWLifebeatThread: -init");
  if ((self=[super init]))
    {
      NSLog(@"GSWLifebeatThread: -init: super init succeeded");
      ASSIGN(_creationDate,[NSDate date]);
      _requestNamingConv=GSWebNamingConv;//GSWNAMES_INDEX or WONAMES_INDEX
    };
  return self;
}

//--------------------------------------------------------------------
-(id)initWithApplication:(GSWApplication*)application
{
  NSLog(@"GSWLifebeatThread: -initWithApplication: %@", application);
  if ((self=[self init]))
    {
      NSLog(@"GSWLifebeatThread: -initWithApplication: self init succeeded");
      _application=application; //don't retain
    }
  return self;
}

//--------------------------------------------------------------------
-(void)dealloc
{
  NSLog(@"GSWLifebeatThread: -dealloc");
  DESTROY(_creationDate);
  [super dealloc];
}

//--------------------------------------------------------------------
-(NSAutoreleasePool*)pool
{
  return _pool;
};

//--------------------------------------------------------------------
-(void)setPool:(NSAutoreleasePool*)pool
   destroyLast:(BOOL)destroy
{
  if (destroy)
    {
      DESTROY(_pool);
    };
  _pool=pool;
};

//--------------------------------------------------------------------
-(void)sendMessage:(NSString*)message
{
  NSLog(@"GSWLifebeatThread: -sendMessage: %@", message);
  
  // Use the URL string directly
  NSLog(@"GSWLifebeatThread: sending request to: %@", message);
  NSLog(@"GSWLifebeatThread: request method: GET");
  
  // Use NSURLRequest to send the HTTP request
  NSURL *url = [NSURL URLWithString:message];
  NSLog(@"GSWLifebeatThread: URL object: %@", url);
  NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
  NSLog(@"GSWLifebeatThread: request object: %@", request);
  [request setHTTPMethod:@"GET"];
  NSLog(@"GSWLifebeatThread: request method: %@", [request HTTPMethod]);
  NSLog(@"GSWLifebeatThread: request URL: %@", [request URL]);
  
  NSLog(@"GSWLifebeatThread: sending synchronous request");
  NSURLResponse *response = nil;
  NSError *error = nil;
  NSData *responseData = [NSURLConnection sendSynchronousRequest:request
                                                 returningResponse:&response
                                                             error:&error];
  NSLog(@"GSWLifebeatThread: response data: %@", responseData);
  
  if (error != nil) {
    NSLog(@"GSWLifebeatThread: error: %@", error);
    NSLog(@"GSWLifebeatThread: error description: %@", [error localizedDescription]);
  } else {
    NSLog(@"GSWLifebeatThread: received response");
  }
}

//--------------------------------------------------------------------
-(void)sendWillStop
{
  NSLog(@"GSWLifebeatThread: -sendWillStop");
  NSString *message = [NSString stringWithFormat:@"http://%@:%d/gswtaskd.gswa/lb/applicationName=%@&applicationHost=%@&applicationPort=%d&message=willStop",
                        _lifebeatHost, _lifebeatPort, _appName, _appHost, _appPort];
  [self sendMessage:message];
}

//--------------------------------------------------------------------
-(void)sendWillCrash
{
  NSLog(@"GSWLifebeatThread: -sendWillCrash");
  NSString *message = [NSString stringWithFormat:@"http://%@:%d/gswtaskd.gswa/lb/applicationName=%@&applicationHost=%@&applicationPort=%d&message=willCrash",
                        _lifebeatHost, _lifebeatPort, _appName, _appHost, _appPort];
  [self sendMessage:message];
}

//--------------------------------------------------------------------
-(void)run:(id)nothing
{
  NSLog(@"GSWLifebeatThread: -run: starting");
  _pool=[NSAutoreleasePool new];
  NSLog(@"GSWLifebeatThread: -run: starting the run loop");

  // Get configuration from the application
  NSString *appName = [_application name];
  NSLog(@"GSWLifebeatThread: -run: application name: %@", appName);
  NSString *appHost = [[_application class] host];
  NSLog(@"GSWLifebeatThread: -run: application host: %@", appHost);
  int appPort = [[_application class] intPort];
  NSLog(@"GSWLifebeatThread: -run: application port: %d", appPort);
  NSString *lifebeatHost = [[_application class] lifebeatDestinationHost];
  NSLog(@"GSWLifebeatThread: -run: lifebeat destination host: %@", lifebeatHost);
  int lifebeatPort = [[_application class] lifebeatDestinationPort];
  NSLog(@"GSWLifebeatThread: -run: lifebeat destination port: %d", lifebeatPort);
  NSTimeInterval interval = [[_application class] lifebeatInterval];
  NSLog(@"GSWLifebeatThread: -run: lifebeat interval: %f", interval);
  
  if (interval < 1) {
    NSLog(@"GSWLifebeatThread: -run: invalid interval (%f), using default", interval);
    interval = 30; //30s default
  }
  NSLog(@"GSWLifebeatThread: -run: using lifebeat interval: %f", interval);

  // Build the base URL
  NSString *baseURL = [NSString stringWithFormat:@"http://%@:%d/gswtaskd.gswa/lb/applicationName=%@&applicationHost=%@&applicationPort=%d&",
                            lifebeatHost,
                            lifebeatPort,
                            appName,
                            appHost,
                            appPort];
  NSLog(@"GSWLifebeatThread: -run: base URL: %@", baseURL);
  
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
  NSLog(@"GSWLifebeatThread: -run: hasStarted message sent");
  NSTimeIntervalSleep(interval);
  NSLog(@"GSWLifebeatThread: -run: entering main loop");
  while(YES)
    {
      NSLog(@"GSWLifebeatThread: -run: lifebeat should be sent now");
      [self sendMessage:[messages objectForKey:@"lifebeat"]];
      NSTimeIntervalSleep(interval);
    };
};

//--------------------------------------------------------------------
-(void)threadExited
{
  NSLog(@"GSWLifebeatThread: -threadExited");
  [self setPool:nil
        destroyLast:YES];
}

//--------------------------------------------------------------------
-(void)writeData:(NSData*)data toHandle:(NSFileHandle*)handle
{
  NSLog(@"GSWLifebeatThread: -writeData: %@", data);
  if (data) {
    [data retain];
    [handle writeData:data];
    [data release];
  }
}

//--------------------------------------------------------------------
-(NSData*)readHeaderFromHandle:(NSFileHandle*)handle
{
  NSLog(@"GSWLifebeatThread: -readHeaderFromHandle");
  // TODO: implement proper header reading
  return nil;
}

//--------------------------------------------------------------------
-(void)writeHeader:(NSData*)header toHandle:(NSFileHandle*)handle
{
  NSLog(@"GSWLifebeatThread: -writeHeader: %@", header);
  // TODO: implement proper header writing
}

//--------------------------------------------------------------------
-(NSString*)reason
{
  NSLog(@"GSWLifebeatThread: -reason");
  return @"Unknown error";
}

@end
