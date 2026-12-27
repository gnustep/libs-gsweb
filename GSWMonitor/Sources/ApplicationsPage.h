/** ApplicationsPage.h - <title>GSWMonitor: Applications Page Component</title>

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

@interface ApplicationsPage : SecurePage
{
  NSArray      *applications;
  NSDictionary *currentApplication;
  NSString     *newApplicationName;
  NSString     *errorMessage;
  NSString     *noticeMessage;
}

/**
 * Get the list of applications, sorted by name, from the configuration
 */
- (NSArray *)applications;

/**
 * Set the list of applications
 */
- (void)setApplications:(NSArray *)value;

/**
 * Get the current application (the repetition's item, an application
 * dictionary)
 */
- (NSDictionary *)currentApplication;

/**
 * Set the current application (the repetition's item)
 */
- (void)setCurrentApplication:(NSDictionary *)value;

/**
 * Get/set the new application name entered by the user
 */
- (NSString *)newApplicationName;
- (void)setNewApplicationName:(NSString *)value;

/**
 * Returns whether any instance of the current application is running,
 * read from the controller's per-host cache.
 */
- (BOOL)isRunningForCurrentApplication;

/**
 * Returns the number of running instances of the current application,
 * read from the controller's per-host cache.
 */
- (NSString *)runningInstancesCountForCurrentApplication;

/**
 * Returns the number of configured instances of the current application,
 * read from the configuration.
 */
- (NSString *)configuredInstancesCountForCurrentApplication;

/**
 * Returns the total number of running instances over all applications
 */
- (NSString *)totalInstancesRunning;

/**
 * Returns the total number of configured instances over all applications
 */
- (NSString *)totalInstancesConfigured;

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
 * Action: add the specified application to the configuration
 */
- (id)addApplication;

/**
 * Action: remove the current application from the configuration
 */
- (id)deleteApplication;

/**
 * Action: open the detail page for the current application
 */
- (id)appDetails;

/**
 * Action: open the configuration page for the current application
 */
- (id)configureApplication;

@end