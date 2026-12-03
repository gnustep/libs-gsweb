/** GSWWebSocketRequestHandler.h - <title>GSWeb: Class GSWWebSocketRequestHandler</title>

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

#ifndef _GSWWebSocketRequestHandler_h__
#define _GSWWebSocketRequestHandler_h__

#import "GSWRequestHandler.h"
#import "GSWUpgradeRequestHandler.h"

/*
 * GSWWebSocketRequestHandler handles the "ws" request handler key. It
 * mirrors GSWDirectActionRequestHandler: the endpoint path after /ws/
 * resolves to an endpoint class implementing the GSWWebSocketEndpoint
 * protocol.
 *
 * It conforms to GSWUpgradeRequestHandler. The worker thread calls
 * upgradeRequest:onHandle: for WebSocket upgrade requests; the normal
 * handleRequest: path is only reached when a ws URL arrives without an
 * upgrade (e.g. no Upgrade header), and replies 426 Upgrade Required.
 */
@interface GSWWebSocketRequestHandler: GSWRequestHandler <GSWUpgradeRequestHandler>
{
  /* Set by upgradeRequest:onHandle: when it returns NO, so the follow-up
   * handleRequest: reply carries the right status code (plan §4.5):
   * 0 = none/no-upgrade (426), 503 = no manager, 400 = bad handshake
   * headers, 403 = origin or endpoint rejection. */
  int _failureStatus;
}

/*
 * Performs the WebSocket handshake on the worker thread's socket:
 * validates the upgrade headers, the Sec-WebSocket-Key/Version, the
 * Origin policy, resolves and instantiates the endpoint, calls
 * webSocketShouldAccept:, writes the 101 response, and hands the
 * socket to the application's GSWWebSocketManager.
 *
 * Returns YES if the manager owns the connection (the worker must skip
 * dispatch + response and must NOT close the handle). Returns NO if an
 * error response was already sent through the normal path.
 */
-(BOOL)upgradeRequest:(GSWRequest*)request onHandle:(NSFileHandle*)handle;

/*
 * Reached only for non-upgrade requests on the ws key. Replies
 * 426 Upgrade Required (or 400 for malformed requests).
 */
-(GSWResponse*)handleRequest:(GSWRequest*)aRequest;

/*
 * Resolves the endpoint class name from the request path, using the
 * same 1-part/2-part logic as GSWActionRequestHandler
 * getRequestActionClassNameInto:classInto:nameInto:forPath:.
 */
-(NSString*)endpointClassNameForRequest:(GSWRequest*)aRequest;

+(id)handler;

@end

#endif // _GSWWebSocketRequestHandler_h__
