/** SecurePage.m - <title>GSWMonitor: Secure Page Component</title>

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

#import "SecurePage.h"
#import "GSWMonitorConfig.h"
#import "Session.h"

@implementation SecurePage

- (BOOL)isLoggedIn
{
  // Open mode: no users are configured, so the application is unauthenticated
  // and every page is accessible without a login.
  if (![[GSWMonitorConfig sharedConfig] hasUsers])
    {
      return YES;
    }

  // hasSession first, so the check never creates a session
  return [self hasSession] && [(Session *) [self session] isLoggedIn];
}

// Don't run actions for logged-out users
- (id<WOActionResults>)invokeActionForRequest:(WORequest *)request
                                    inContext:(WOContext *)context
{
  if (![self isLoggedIn])
    return nil;
  return [super invokeActionForRequest:request inContext:context];
}

// Send a redirect instead of the page
- (void)appendToResponse:(WOResponse *)response inContext:(WOContext *)context
{
  if (![self isLoggedIn])
    {
      [response setStatus:302];
      [response setHeader:[context directActionURLForActionNamed:@"default"
                                                 queryDictionary:nil]
                   forKey:@"location"];
      return;
    }
  [super appendToResponse:response inContext:context];
}

@end