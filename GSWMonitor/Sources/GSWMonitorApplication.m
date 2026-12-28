/** GSWMonitorApplication.m - <title>GSWMonitor: Main Application Class</title>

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

#include <GNUstepBase/NSObject+GNUstepBase.h>
#import "GSWMonitorApplication.h"
#import "GSWMonitorConfig.h"
#import "GSWMonitorController.h"

@implementation GSWMonitorApplication

- (id)init
{
  self = [super init];
  if (self)
    {
      [self startMonitoring];
    }
  return self;
}

- (GSWMonitorConfig *)config
{
  return [GSWMonitorConfig sharedConfig];
}

- (void)startMonitoring
{
  // Start the scheduled refresh of the host status cache so it is
  // populated on a schedule from the moment the app starts, independent
  // of when a page is first rendered.
  [[GSWMonitorController sharedController] startScheduledRefresh];
}

/**
 * A request arrived carrying a session ID that could not be restored (the
 * session timed out or is unknown). The framework default would render the
 * GSWSessionRestorationErrorPage ("Your session has timed out"). Instead we
 * redirect to the sessionless login direct action so the user can simply log
 * in again. The expired=1 query item lets the login page show a short notice.
 */
- (GSWResponse *)handleSessionRestorationErrorInContext:(GSWContext *)aContext
{
  GSWResponse         *response = [[[GSWResponse alloc] init] autorelease];
  GSWDynamicURLString *url;

  url =
    [aContext directActionURLForActionNamed:@"default"
                            queryDictionary:[NSDictionary
                                              dictionaryWithObject:@"1"
                                                            forKey:@"expired"]];
  [response setStatus:302];
  [response setHeader:url forKey:GSWHTTPHeader_Location];

  return response;
}

- (void)dealloc
{
  [[GSWMonitorController sharedController] stopScheduledRefresh];
  [super dealloc];
}

@end