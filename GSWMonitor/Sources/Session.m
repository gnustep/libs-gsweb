/** GSWMonitorSession.m - <title>GSWMonitor: Session Class</title>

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

#import "Session.h"

@implementation Session

- (id)init
{
  self = [super init];
  if (self)
    {
      _justCreated = YES;
      [self setTimeOut:60 * 2];
    }
  return self;
}

- (void)awakeInContext:(WOContext *)aContext
{
  if (_justCreated)
    {
      _justCreated = NO;
      NSLog(@"Session created: %@ caused by request: %@", self,
            [[aContext request] uri]);
    }
  [super awakeInContext:aContext];
}

- (void)dealloc
{
  RELEASE(_username);
  [super dealloc];
}

- (void)logOut
{
  DESTROY(_username);
  _isAdmin = NO;
  [self setTimeOut:60 * 2];
}

- (BOOL)isLoggedIn
{
  return ((_username != nil) && [_username length]);
}

- (NSString *)username
{
  return _username;
}

- (void)setUserName:(NSString *)username
{
  ASSIGN(_username, username);
  [self setTimeOut:60 * 30];
}

- (BOOL)isAdmin
{
  return _isAdmin;
}

- (void)setIsAdmin:(BOOL)isAdmin
{
  _isAdmin = isAdmin;
}

@end
