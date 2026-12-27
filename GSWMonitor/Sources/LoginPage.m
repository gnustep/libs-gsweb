/** LoginPage.m - <title>GSWMonitor: Login Page Component</title>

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

#import "LoginPage.h"

@implementation LoginPage

- (void)dealloc
{
  RELEASE(_username);
  RELEASE(_errorMessage);
  [super dealloc];
}

- (NSString *)username
{
  return _username;
}

- (void)setUsername:(NSString *)username
{
  ASSIGN(_username, username);
}

- (NSString *)errorMessage
{
  return _errorMessage;
}

- (void)setErrorMessage:(NSString *)errorMessage
{
  ASSIGN(_errorMessage, errorMessage);
}

- (BOOL)hasError
{
  return [_errorMessage length] > 0;
}

// A direct action URL (.../wa/login) carries no session ID, so the form can
// be submitted without a session being created.
- (NSString *)loginURL
{
  return [[self context] directActionURLForActionNamed:@"login"
                                       queryDictionary:nil];
}

@end