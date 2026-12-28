/** UsersPage.m - <title>GSWMonitor: Users Page Component</title>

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

#import "UsersPage.h"
#import "GSWMonitorConfig.h"
#import "Session.h"

// Comparison function for sorting user dictionaries by user name,
// case-insensitive ascending. Dictionaries without a name sort last.
static NSComparisonResult
compareUsersByName(id user1, id user2, void *context)
{
  NSString *name1 = nil, *name2 = nil;

  if ([user1 isKindOfClass:[NSDictionary class]])
    {
      name1 = [user1 objectForKey:@"username"];
    }
  if ([user2 isKindOfClass:[NSDictionary class]])
    {
      name2 = [user2 objectForKey:@"username"];
    }

  if (name1 == nil)
    {
      return (name2 == nil) ? (NSComparisonResult) NSOrderedSame
                            : (NSComparisonResult) NSOrderedDescending;
    }
  if (name2 == nil)
    {
      return (NSComparisonResult) NSOrderedAscending;
    }

  return [name1 compare:name2 options:NSCaseInsensitiveSearch];
}

@implementation UsersPage

//--------------------------------------------------------------------
// Mode predicates

- (BOOL)isOpenMode
{
  return ![[GSWMonitorConfig sharedConfig] hasUsers];
}

- (BOOL)isAdminUser
{
  if (![self hasSession])
    {
      return NO;
    }

  return [(Session *) [self session] isAdmin];
}

//--------------------------------------------------------------------
// Accessors for the users list

- (NSArray *)users
{
  // The user list is managed by the configuration singleton. It is sorted
  // by user name for display; the repetition item is the user dictionary,
  // so the template bindings use key paths (currentUser.username).
  NSArray *users = [[GSWMonitorConfig sharedConfig] users];

  return [users sortedArrayUsingFunction:compareUsersByName context:nil];
}

- (NSDictionary *)currentUser
{
  return currentUser;
}

- (void)setCurrentUser:(NSDictionary *)value
{
  ASSIGN(currentUser, value);
}

//--------------------------------------------------------------------
// Accessors for the add-user form

- (NSString *)newUsername
{
  return newUsername;
}

- (void)setNewUsername:(NSString *)value
{
  ASSIGN(newUsername, value);
}

- (NSString *)newPassword
{
  return newPassword;
}

- (void)setNewPassword:(NSString *)value
{
  ASSIGN(newPassword, value);
}

- (NSString *)newPassword2
{
  return newPassword2;
}

- (void)setNewPassword2:(NSString *)value
{
  ASSIGN(newPassword2, value);
}

//--------------------------------------------------------------------
// Accessors for the own-password form

- (NSString *)oldPassword
{
  return oldPassword;
}

- (void)setOldPassword:(NSString *)value
{
  ASSIGN(oldPassword, value);
}

- (NSString *)ownNewPassword
{
  return ownNewPassword;
}

- (void)setOwnNewPassword:(NSString *)value
{
  ASSIGN(ownNewPassword, value);
}

- (NSString *)ownNewPassword2
{
  return ownNewPassword2;
}

- (void)setOwnNewPassword2:(NSString *)value
{
  ASSIGN(ownNewPassword2, value);
}

//--------------------------------------------------------------------
// Accessors for the open-mode first-user form

- (NSString *)firstUsername
{
  return firstUsername;
}

- (void)setFirstUsername:(NSString *)value
{
  ASSIGN(firstUsername, value);
}

- (NSString *)firstPassword
{
  return firstPassword;
}

- (void)setFirstPassword:(NSString *)value
{
  ASSIGN(firstPassword, value);
}

- (NSString *)firstPassword2
{
  return firstPassword2;
}

- (void)setFirstPassword2:(NSString *)value
{
  ASSIGN(firstPassword2, value);
}

//--------------------------------------------------------------------
// Accessors for error and notice messages

- (NSString *)errorMessage
{
  return errorMessage;
}

- (void)setErrorMessage:(NSString *)value
{
  ASSIGN(errorMessage, value);
}

- (NSString *)noticeMessage
{
  return noticeMessage;
}

- (void)setNoticeMessage:(NSString *)value
{
  ASSIGN(noticeMessage, value);
}

- (BOOL)hasError
{
  return (errorMessage != nil && [errorMessage length] > 0);
}

- (BOOL)hasNotice
{
  return (noticeMessage != nil && [noticeMessage length] > 0);
}

//--------------------------------------------------------------------
// Helpers

// Number of users carrying the admin flag.
- (NSUInteger)adminCount
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *users = [config users];
  NSUInteger        count = 0;

  NSUInteger i;
  for (i = 0; i < [users count]; i++)
    {
      id user = [users objectAtIndex:i];

      if ([user isKindOfClass:[NSDictionary class]] &&
          [[user objectForKey:@"isAdmin"] boolValue])
        {
          count++;
        }
    }

  return count;
}

// The user name the current session is logged in as, or nil.
- (NSString *)sessionUsername
{
  if (![self hasSession])
    {
      return nil;
    }

  return [(Session *) [self session] username];
}

//--------------------------------------------------------------------
// Actions

- (id)createFirstUser
{
  WORequest        *request = [[self context] request];
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSString         *username = [request formValueForKey:@"firstUsername"];
  NSString         *password = [request formValueForKey:@"firstPassword"];
  NSString         *password2 = [request formValueForKey:@"firstPassword2"];

  if (![self isOpenMode])
    {
      [self setErrorMessage:@"Users are already configured."];
      return self;
    }

  if (username == nil || [username length] == 0)
    {
      [self setErrorMessage:@"Please enter a user name."];
      return self;
    }
  if (password == nil || [password length] == 0)
    {
      [self setErrorMessage:@"Please enter a password."];
      return self;
    }
  if (![password isEqual:password2])
    {
      [self setErrorMessage:@"The passwords do not match."];
      return self;
    }

  // The first user is always the admin; this bootstraps the admin rights.
  if (![config addUserWithName:username password:password isAdmin:YES])
    {
      [self setErrorMessage:[NSString
                              stringWithFormat:@"\"%@\" could not be added.",
                                               username]];
      return self;
    }
  [config saveChanges];

  // Log the current session in as the new admin user and go to the
  // applications page. From now on the application requires a login.
  Session *session = (Session *) [self session];
  [session setUserName:username];
  [session setIsAdmin:YES];

  return [self pageWithName:@"ApplicationsPage"];
}

- (id)addUser
{
  WORequest        *request = [[self context] request];
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSString         *username = [request formValueForKey:@"newUsername"];
  NSString         *password = [request formValueForKey:@"newPassword"];
  NSString         *password2 = [request formValueForKey:@"newPassword2"];

  if (![self isAdminUser])
    {
      [self setErrorMessage:@"Only admins may manage users."];
      return self;
    }

  if (username == nil || [username length] == 0)
    {
      [self setErrorMessage:@"Please enter a user name."];
      return self;
    }
  if (password == nil || [password length] == 0)
    {
      [self setErrorMessage:@"Please enter a password."];
      return self;
    }
  if (![password isEqual:password2])
    {
      [self setErrorMessage:@"The passwords do not match."];
      return self;
    }

  // New users are added without the admin flag; an admin can grant it on
  // the user's row afterwards.
  if (![config addUserWithName:username password:password isAdmin:NO])
    {
      [self
        setErrorMessage:[NSString stringWithFormat:
                                    @"\"%@\" could not be added; the user name "
                                    @"may already be taken.",
                                    username]];
      return self;
    }
  [config saveChanges];

  [self setNoticeMessage:[NSString
                           stringWithFormat:@"\"%@\" was added.", username]];
  [self setNewUsername:@""];
  [self setNewPassword:@""];
  [self setNewPassword2:@""];
  return self;
}

- (id)deleteUser
{
  NSString         *name = [currentUser objectForKey:@"username"];
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];

  if (![self isAdminUser])
    {
      [self setErrorMessage:@"Only admins may manage users."];
      return self;
    }

  if (name == nil || [name length] == 0)
    {
      [self setErrorMessage:@"No user was specified for removal."];
      return self;
    }

  // Never allow the session to be left logged in as a deleted user.
  if ([[self sessionUsername] isEqual:name])
    {
      [self setErrorMessage:@"You cannot delete the user you are logged in "
                            @"as."];
      return self;
    }

  // The last remaining admin must not be deleted.
  if ([[currentUser objectForKey:@"isAdmin"] boolValue] &&
      [self adminCount] <= 1)
    {
      [self setErrorMessage:@"The last admin cannot be deleted."];
      return self;
    }

  if ([config removeUserWithName:name])
    {
      [config saveChanges];

      [self setNoticeMessage:[NSString
                               stringWithFormat:@"\"%@\" was removed.", name]];
    }
  else
    {
      [self
        setErrorMessage:
          [NSString
            stringWithFormat:@"\"%@\" was not found in the user list.", name]];
    }

  return self;
}

- (id)toggleAdmin
{
  NSString         *name = [currentUser objectForKey:@"username"];
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  BOOL wasAdmin = [[currentUser objectForKey:@"isAdmin"] boolValue];

  if (![self isAdminUser])
    {
      [self setErrorMessage:@"Only admins may manage users."];
      return self;
    }

  if (name == nil || [name length] == 0)
    {
      [self setErrorMessage:@"No user was specified."];
      return self;
    }

  // Demoting the last remaining admin would lock everyone out of user
  // management.
  if (wasAdmin && [self adminCount] <= 1)
    {
      [self setErrorMessage:@"The last admin cannot be demoted."];
      return self;
    }

  if ([config setAdminFlag:!wasAdmin forUser:name])
    {
      [config saveChanges];

      [self
        setNoticeMessage:[NSString stringWithFormat:@"\"%@\" is now %@.", name,
                                                    wasAdmin ? @"a normal user"
                                                             : @"an admin"]];
    }
  else
    {
      [self
        setErrorMessage:
          [NSString
            stringWithFormat:@"\"%@\" was not found in the user list.", name]];
    }

  return self;
}

- (id)setUserPassword
{
  WORequest        *request = [[self context] request];
  NSString         *name = [currentUser objectForKey:@"username"];
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSString         *password = [request formValueForKey:@"rowPassword1"];
  NSString         *password2 = [request formValueForKey:@"rowPassword2"];

  if (![self isAdminUser])
    {
      [self setErrorMessage:@"Only admins may manage users."];
      return self;
    }

  if (name == nil || [name length] == 0)
    {
      [self setErrorMessage:@"No user was specified."];
      return self;
    }
  if (password == nil || [password length] == 0)
    {
      [self setErrorMessage:@"Please enter a password."];
      return self;
    }
  if (![password isEqual:password2])
    {
      [self setErrorMessage:@"The passwords do not match."];
      return self;
    }

  if ([config setPassword:password forUser:name])
    {
      [config saveChanges];

      [self setNoticeMessage:
              [NSString
                stringWithFormat:@"The password of \"%@\" was changed.", name]];
    }
  else
    {
      [self
        setErrorMessage:
          [NSString
            stringWithFormat:@"\"%@\" was not found in the user list.", name]];
    }

  return self;
}

- (id)changeOwnPassword
{
  WORequest        *request = [[self context] request];
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSString         *username = [self sessionUsername];
  NSString         *old = [request formValueForKey:@"oldPassword"];
  NSString         *password = [request formValueForKey:@"ownNewPassword"];
  NSString         *password2 = [request formValueForKey:@"ownNewPassword2"];

  if (username == nil)
    {
      [self setErrorMessage:@"You are not logged in."];
      return self;
    }
  if (old == nil || [old length] == 0)
    {
      [self setErrorMessage:@"Please enter your current password."];
      return self;
    }
  if (![config validateUser:username password:old])
    {
      [self setErrorMessage:@"Your current password is incorrect."];
      return self;
    }
  if (password == nil || [password length] == 0)
    {
      [self setErrorMessage:@"Please enter a new password."];
      return self;
    }
  if (![password isEqual:password2])
    {
      [self setErrorMessage:@"The new passwords do not match."];
      return self;
    }

  if ([config setPassword:password forUser:username])
    {
      [config saveChanges];

      [self setNoticeMessage:@"Your password was changed."];
      [self setOldPassword:@""];
      [self setOwnNewPassword:@""];
      [self setOwnNewPassword2:@""];
    }
  else
    {
      [self setErrorMessage:@"Your password could not be changed."];
    }

  return self;
}

//--------------------------------------------------------------------
// Memory management

- (void)dealloc
{
  RELEASE(currentUser);
  RELEASE(newUsername);
  RELEASE(newPassword);
  RELEASE(newPassword2);
  RELEASE(oldPassword);
  RELEASE(ownNewPassword);
  RELEASE(ownNewPassword2);
  RELEASE(firstUsername);
  RELEASE(firstPassword);
  RELEASE(firstPassword2);
  RELEASE(errorMessage);
  RELEASE(noticeMessage);
  [super dealloc];
}

@end