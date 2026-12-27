/** SecurePage.h - <title>GSWMonitor: Secure Page Component</title>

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
 * SecurePage is the base class for pages that require a logged-in user.
 *
 * If the session is missing or the user is not logged in, actions are not
 * run and the page is replaced by a redirect to the login direct action,
 * which renders the login form without creating a session.
 */
@interface SecurePage : WOComponent
{}

/**
 * Returns YES if the current session exists and the user is logged in.
 *
 * The session is checked with hasSession first, so this never creates a
 * session just to test for one.
 */
- (BOOL)isLoggedIn;

@end