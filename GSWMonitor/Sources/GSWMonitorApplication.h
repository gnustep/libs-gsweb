/** GSWMonitorApplication.h - <title>GSWMonitor: Main Application Class</title>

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

@class GSWMonitorConfig;

//====================================================================
@interface GSWMonitorApplication : WOApplication
{}

/**
 * Return the configuration manager
 */
- (GSWMonitorConfig *)config;

/**
 * Start the scheduled refresh of the host status cache
 */
- (void)startMonitoring;

/**
 * Redirect a request with an expired (or unknown) session to the login page
 * instead of showing the framework's "session has timed out" error page.
 */
- (GSWResponse *)handleSessionRestorationErrorInContext:(GSWContext *)aContext;

@end