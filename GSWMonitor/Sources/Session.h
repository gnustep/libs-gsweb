/** GSWMonitorSession.h - <title>GSWMonitor: Session Class</title>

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
 * Session manages user session state for the monitor application.
 * This is a WOSession subclass that handles authentication and session
 * management.
 */
@interface Session : WOSession
{
  NSString *_username;
  BOOL      _justCreated;
  BOOL      _isAdmin;
}

/**
 * Initialize a new session. The framework instantiates the session class via
 * -new when it creates a session, so this method runs exactly once per new
 * session (restoring an existing session does not call -init).
 */
- (id)init;

/**
 * Called by the framework with the request context right after a session is
 * created (and on every later request that reuses the session). Logs the
 * request that caused this session to be created.
 */
- (void)awakeInContext:(WOContext *)aContext;

/**
 * Log out
 */
- (void)logOut;

/**
 * Check if user is logged in
 */
- (BOOL)isLoggedIn;

/**
 * Get current username
 */
- (NSString *)username;

/**
 * Set the username for this session
 */
- (void)setUserName:(NSString *)username;

/**
 * Whether the logged-in user has the admin flag (may edit users)
 */
- (BOOL)isAdmin;

/**
 * Set the admin flag for this session
 */
- (void)setIsAdmin:(BOOL)isAdmin;

@end
