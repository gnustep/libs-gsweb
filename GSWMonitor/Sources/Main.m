/** Main.m - <title>GSWMonitor: Main Component</title>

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

#import <WebObjects/WebObjects.h>
#import "Main.h"
#import "GSWMonitorConfig.h"

@implementation Main

// With users configured, the login direct-action URL (.../wa/login) carries
// no session ID, so redirecting here does not create a session. The login
// form itself is rendered by the sessionless DirectAction.
//
// In open mode (no users configured yet) there is nothing to log in to, so
// Main redirects straight to the users page, where the first (admin) user is
// created. The component request creates a session for the page, so its
// forms can act on it.
- (NSString *)loginURL
{
  if (![[GSWMonitorConfig sharedConfig] hasUsers])
    {
      GSWDynamicURLString *url = [[self context]
        urlWithRequestHandlerKey:GSWOPTValue_ComponentRequestHandlerKey
                                   [GSWebNamingConv]
                            path:GSWJoinedStrings(
                                   2, @"UsersPage",
                                   GSWPagePSuffix[GSWebNamingConv])
                     queryString:nil];
      return url;
    }

  return [[self context] directActionURLForActionNamed:@"login"
                                       queryDictionary:nil];
}

@end