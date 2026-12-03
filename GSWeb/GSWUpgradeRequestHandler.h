/** GSWUpgradeRequestHandler.h - <title>GSWeb: Protocol GSWUpgradeRequestHandler</title>

    Copyright (C) 2026 Free Software Foundation, Inc.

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

#ifndef _GSWUpgradeRequestHandler_h__
#define _GSWUpgradeRequestHandler_h__

@class GSWRequest;
@class NSFileHandle;

/*
 * GSWUpgradeRequestHandler is a protocol for request handlers that support
 * protocol upgrades (e.g. WebSocket). The worker thread checks whether the
 * request handler conforms to this protocol; if so, it calls
 * upgradeRequest:onHandle: instead of the normal dispatch+response path.
 *
 * If the method returns YES, the handler (or the manager it delegates to)
 * owns the connection: the worker thread must skip dispatch and response
 * and must NOT call closeFile on the handle.
 *
 * If it returns NO, the handler has already replied with an error through
 * the normal response path, and the worker thread continues to normal cleanup.
 */
@protocol GSWUpgradeRequestHandler <NSObject>

-(BOOL)upgradeRequest:(GSWRequest*)request onHandle:(NSFileHandle*)handle;

@end

#endif // _GSWUpgradeRequestHandler_h__
