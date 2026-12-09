/** GSWAdminAction.h - <title>GSWeb: Class GSWAdminAction</title>

   Copyright (C) 2026 Free Software Foundation, Inc.
   
   Written by:	David Wetzel <dave@turbocat.de>
   Date: 	Dec 2026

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
**/

#ifndef _GSWAdminAction_h__
	#define _GSWAdminAction_h__

#include "GSWDirectAction.h"

//====================================================================
/**
 * GSWAdminAction handles administrative requests from wotaskd/gswtaskd.
 * It provides control over application lifecycle (terminate, refuse/accept sessions)
 * and returns statistics about the running application.
 */
@interface GSWAdminAction : GSWDirectAction
{
}

/**
 * Returns "ALIVE" as a simple health check.
 */
-(id<GSWActionResults>)pingAction;

/**
 * Handles instance management commands (REFUSE, ACCEPT, TERMINATE, STATISTICS).
 * Expects JSON in the request body with commandInstance and queryInstance keys.
 */
-(id<GSWActionResults>)instanceRequestAction;

@end

#endif //_GSWAdminAction_h__
