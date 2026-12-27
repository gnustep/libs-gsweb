/** HostsPage.h - <title>GSWMonitor: Hosts Page Component</title>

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

@interface HostsPage : SecurePage
{
  NSArray  *hosts;
  NSString *newHost;
  NSString *errorMessage;
  NSString *noticeMessage;
  NSString *currentHost;
}

/**
 * Get the list of hosts from the configuration
 */
- (NSArray *)hosts;

/**
 * Set the list of hosts
 */
- (void)setHosts:(NSArray *)value;

/**
 * Returns "Yes" or "No" for whether the current host's GSWTaskD answered
 * a REST call, read from the controller's per-host cache.
 */
- (NSString *)availabilityForCurrentHost;

/**
 * Returns the number of instances the current host's GSWTaskD knows about,
 * read from the controller's per-host cache.
 */
- (NSNumber *)instanceCountForCurrentHost;

/**
 * Get/set the new host name entered by the user
 */
- (NSString *)newHost;
- (void)setNewHost:(NSString *)value;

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
 * Action: add a host to the configuration
 */
- (id)addHost;

/**
 * Action: remove a host from the configuration
 */
- (id)removeHost;

@end
