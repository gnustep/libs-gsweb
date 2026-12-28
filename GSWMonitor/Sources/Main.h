/** Main.h - <title>GSWMonitor: Main Component</title>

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
 * Main is the default page name. It no longer renders the login form itself;
 * instead it redirects to the sessionless login direct action so that no
 * session is created just by viewing the (old) main page. In open mode (no
 * users configured) it redirects to the users page instead, where the first
 * (admin) user is created.
 */
@interface Main : WOComponent
{}

/**
 * The URL Main redirects to: the login direct-action URL (.../wa/login) when
 * users are configured, or the users page URL in open mode.
 */
- (NSString *)loginURL;

@end