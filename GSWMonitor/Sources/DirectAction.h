/** DirectAction.h - <title>GSWMonitor: Direct Action Class</title>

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

/**
 * DirectAction handles direct actions for the GSWMonitor application.
 *
 * Direct actions are sessionless by default: a dispatch creates a context but
 * no session. The login flow relies on this. The default action renders the
 * login form without creating a session, and the login action only creates a
 * session once the submitted credentials have been validated. An abandoned
 * login page therefore never leaves a session behind.
 */
@interface DirectAction : WODirectAction
{}

/**
 * Render the login form (sessionless). This is the default direct action, so
 * a clean entry into the application lands here instead of on a component.
 */
- (id<WOActionResults>)defaultAction;

/**
 * Handle the login form submission. On a valid POST the session is created
 * here and the user is taken to the applications page; otherwise the login
 * form is re-rendered with an error message and no session is created.
 */
- (id<WOActionResults>)loginAction;

/**
 * Validate user credentials
 */
- (BOOL)isValidUser:(NSString *)username password:(NSString *)password;

@end