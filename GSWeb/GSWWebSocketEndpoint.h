/** GSWWebSocketEndpoint.h - <title>GSWeb: Protocol GSWWebSocketEndpoint</title>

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

#ifndef _GSWWebSocketEndpoint_h__
#define _GSWWebSocketEndpoint_h__

@class GSWRequest;
@class GSWWebSocketConnection;

/*
 * GSWWebSocketEndpoint is the protocol that application code implements
 * to handle WebSocket connections. One endpoint instance is created per
 * connection and destroyed when the connection closes.
 *
 * Threading rules:
 * - All callbacks except webSocketDidOpen: run on the manager's I/O thread.
 * - webSocketDidOpen: runs on the worker thread (the thread that handled the
 *   HTTP upgrade request). Keep it brief.
 * - Endpoints must not block the I/O thread: long work must be dispatched
 *   to the app's own worker queue (e.g. NSOperationQueue), then call
 *   sendText:/sendData: (which are thread-safe).
 * - Endpoints that touch shared state (databases, in-memory registries)
 *   need their own synchronization or their own editing contexts; neither
 *   the I/O thread nor the worker thread is a main thread, and neither has
 *   a default editing context.
 * - webSocketDidOpen: is where the endpoint resolves the user (from the
 *   connection's userID) and sets up per-connection state.
 */
@protocol GSWWebSocketEndpoint <NSObject>

/*
 * Optional: called on the worker thread during handshake, before 101 is sent.
 * Return NO to reject (manager sends 401/403).
 */
-(BOOL)webSocketShouldAccept:(GSWRequest*)request;

/*
 * Required: connection established (101 sent). Worker thread.
 */
-(void)webSocketDidOpen:(GSWWebSocketConnection*)connection;

/*
 * Required: a complete text message (fragments reassembled). I/O thread.
 */
-(void)webSocket:(GSWWebSocketConnection*)connection
   didReceiveText:(NSString*)text;

/*
 * Optional: a complete binary message. I/O thread.
 */
-(void)webSocket:(GSWWebSocketConnection*)connection
   didReceiveData:(NSData*)data;

/*
 * Optional: ping received (manager auto-pongs; this is notification only).
 */
-(void)webSocket:(GSWWebSocketConnection*)connection
    didReceivePing:(NSData*)payload;

/*
 * Required: connection closed. I/O thread. code is the RFC 6455 code.
 */
-(void)webSocket:(GSWWebSocketConnection*)connection
       closeCode:(int)code
          reason:(NSString*)reason;

@end

#endif // _GSWWebSocketEndpoint_h__
