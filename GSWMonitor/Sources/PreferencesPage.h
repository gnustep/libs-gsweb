/** PreferencesPage.h - <title>GSWMonitor: Preferences Page Component</title>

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

@interface PreferencesPage : SecurePage
{
  NSString *adminPassword1;
  NSString *adminPassword2;
}

/**
 * Get the first admin password field
 */
- (NSString *)adminPassword1;

/**
 * Set the first admin password field
 */
- (void)setAdminPassword1:(NSString *)value;

/**
 * Get the second admin password field
 */
- (NSString *)adminPassword2;

/**
 * Set the second admin password field
 */
- (void)setAdminPassword2:(NSString *)value;

@end