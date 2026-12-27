/** LoginPage.h - <title>GSWMonitor: Login Page Component</title>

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
 * LoginPage renders the login form.
 *
 * It is rendered by a sessionless direct action, so no session exists while
 * this page is shown. The form posts to the login direct action URL, which
 * creates the session only after the credentials have been validated. An
 * abandoned login page therefore never leaves a session behind.
 */
@interface LoginPage : WOComponent
{
  NSString *_username;
  NSString *_errorMessage;
}

/**
 * Username to re-display in the form after a failed login (may be nil)
 */
- (NSString *)username;
- (void)setUsername:(NSString *)username;

/**
 * Error message to display above the form (may be nil)
 */
- (NSString *)errorMessage;
- (void)setErrorMessage:(NSString *)errorMessage;

/**
 * Returns YES if an error message should be displayed
 */
- (BOOL)hasError;

/**
 * The login direct-action URL the form posts to. This URL carries no session
 * ID, so submitting the form does not require (or create) a session.
 */
- (NSString *)loginURL;

@end