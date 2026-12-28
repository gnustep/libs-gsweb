/** UsersPage.h - <title>GSWMonitor: Users Page Component</title>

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
#import "SecurePage.h"

/**
 * UsersPage manages the application's users.
 *
 * In open mode (no users configured yet) the page shows a form to create the
 * first user, who automatically becomes the admin and is logged in with the
 * current session. Once users exist the page requires a logged-in user:
 * admins see the full user list and can add users, change their passwords,
 * toggle the admin flag and delete users; normal users only see a form to
 * change their own password. The last remaining admin can neither be deleted
 * nor demoted.
 */
@interface UsersPage : SecurePage
{
  NSDictionary *currentUser;
  NSString     *newUsername;
  NSString     *newPassword;
  NSString     *newPassword2;
  NSString     *oldPassword;
  NSString     *ownNewPassword;
  NSString     *ownNewPassword2;
  NSString     *firstUsername;
  NSString     *firstPassword;
  NSString     *firstPassword2;
  NSString     *errorMessage;
  NSString     *noticeMessage;
}

/**
 * Returns YES while no users are configured, i.e. the page is in open mode
 * and shows the first-user form.
 */
- (BOOL)isOpenMode;

/**
 * Returns YES if the logged-in user carries the admin flag.
 */
- (BOOL)isAdminUser;

/**
 * Get the list of users, sorted by username, for the repetition.
 */
- (NSArray *)users;

/**
 * Get the current user (the repetition's item, a user dictionary)
 */
- (NSDictionary *)currentUser;

/**
 * Set the current user (the repetition's item)
 */
- (void)setCurrentUser:(NSDictionary *)value;

/**
 * Get/set the new user name entered in the add-user form
 */
- (NSString *)newUsername;
- (void)setNewUsername:(NSString *)value;

/**
 * Get/set the new password and its confirmation (add-user form)
 */
- (NSString *)newPassword;
- (void)setNewPassword:(NSString *)value;

- (NSString *)newPassword2;
- (void)setNewPassword2:(NSString *)value;

/**
 * Get/set the old password and the new password with its confirmation
 * (own-password form)
 */
- (NSString *)oldPassword;
- (void)setOldPassword:(NSString *)value;

- (NSString *)ownNewPassword;
- (void)setOwnNewPassword:(NSString *)value;

- (NSString *)ownNewPassword2;
- (void)setOwnNewPassword2:(NSString *)value;

/**
 * Get/set the user name, password and password confirmation of the
 * open-mode first-user form
 */
- (NSString *)firstUsername;
- (void)setFirstUsername:(NSString *)value;

- (NSString *)firstPassword;
- (void)setFirstPassword:(NSString *)value;

- (NSString *)firstPassword2;
- (void)setFirstPassword2:(NSString *)value;

/**
 * Get the error message to display (if any)
 */
- (NSString *)errorMessage;
- (void)setErrorMessage:(NSString *)value;

/**
 * Get the notice message to display (if any)
 */
- (NSString *)noticeMessage;
- (void)setNoticeMessage:(NSString *)value;

/**
 * Returns YES if there is an error message to display
 */
- (BOOL)hasError;

/**
 * Returns YES if there is a notice message to display
 */
- (BOOL)hasNotice;

/**
 * Action: create the first user in open mode. The user becomes the admin and
 * the current session is logged in with it.
 */
- (id)createFirstUser;

/**
 * Action: add a new (non-admin) user from the add-user form
 */
- (id)addUser;

/**
 * Action: delete the current user from the table. Refused for the last
 * remaining admin and for the user the session is logged in as.
 */
- (id)deleteUser;

/**
 * Action: toggle the admin flag of the current user. Demoting the last
 * remaining admin is refused.
 */
- (id)toggleAdmin;

/**
 * Action: set a new password for the current user (admin only)
 */
- (id)setUserPassword;

/**
 * Action: change the password of the user the session is logged in as
 */
- (id)changeOwnPassword;

@end