/** DirectAction.m - <title>GSWMonitor: Direct Action Class</title>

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

#import "DirectAction.h"
#import "LoginPage.h"
#import "Session.h"

@implementation DirectAction

/**
 * The default direct action renders the login form. Direct actions are
 * sessionless by default, so showing the form does not create a session.
 *
 * When a session has expired, GSWMonitorApplication redirects here with
 * expired=1 (see handleSessionRestorationErrorInContext:); the login form is
 * then shown with a short notice instead of the framework's "session has
 * timed out" error page.
 */
- (id<WOActionResults>)defaultAction
{
  LoginPage *page = (LoginPage *) [self pageWithName:@"LoginPage"];

  if ([[self request] stringFormValueForKey:@"expired"] != nil)
    {
      [page setErrorMessage:@"Your session has expired. Please log in again."];
    }

  return page;
}

/**
 * Handle the login form submission.
 *
 * The form posts to this direct action URL (.../wa/login), which carries no
 * session ID. A session is only created once the credentials have been
 * validated, so a failed login (or an abandoned form) leaves no session.
 */
- (id<WOActionResults>)loginAction
{
  WORequest *request = [self request];
  NSString  *username = [request formValueForKey:@"username"];
  NSString  *password = [request formValueForKey:@"password"];

  if ([[[request method] uppercaseString] isEqualToString:@"POST"])
    {
      if ([self isValidUser:username password:password])
	{
	  // Asking for the session creates one; up to this point the request
	  // has been sessionless.
	  Session *session = (Session *) [self session];
	  [session setUserName:username];
	  return [self pageWithName:@"ApplicationsPage"];
	}

      LoginPage *page = (LoginPage *) [self pageWithName:@"LoginPage"];
      [page setUsername:username];
      [page setErrorMessage:@"Invalid username or password."];
      return page;
    }

  // A plain GET (e.g. the redirect from Main after logout) just shows the
  // form again, without an error message and without a session.
  return [self pageWithName:@"LoginPage"];
}

/**
 * Validate user credentials
 */
- (BOOL)isValidUser:(NSString *)username password:(NSString *)password
{
  // TODO: Implement actual user validation
  // For now, accept any non-empty username/password
  return ([username length] > 0 && [password length] > 0);
}

@end
