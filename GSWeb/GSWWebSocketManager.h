/** GSWWebSocketManager.h - <title>GSWeb: Class GSWWebSocketManager</title>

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

#ifndef _GSWWebSocketManager_h__
#define _GSWWebSocketManager_h__

#import "GSWWebSocketBus.h"

@class GSWApplication;
@class GSWWebSocketConnection;
@class GSWRequest;
@class NSFileHandle;

/*
 * GSWWebSocketManager is the central WebSocket manager for a GSWeb application.
 * One instance per app process, created by GSWApplication when multi-thread
 * mode is active.
 *
 * Responsibilities:
 * - Single I/O thread with its own run loop that watches all connections'
 *   file descriptors for readability and writability
 * - Reads frames for all connections, decodes them, dispatches endpoint
 *   callbacks on the I/O thread
 * - Serializes all writes using non-blocking I/O and write-readiness
 *   notification, so a slow client can never stall the thread
 * - Connection registry: connection ID → GSWWebSocketConnection
 * - Safety enforcement: max connections, send-queue caps, idle ping/pong
 *   timers, message-size cap, maximum lifetime
 * - Bus interface for multi-instance fan-out
 * - Lifecycle: starts with the app, drains on shutdown
 *
 * The public API (acceptConnection:, sendText:toKey:) is thread-safe.
 */
@interface GSWWebSocketManager : NSObject
{
  /* Application back-reference */
  GSWApplication* _app;

  /* I/O thread */
  NSThread* _ioThread;
  NSRunLoop* _ioRunLoop;
  BOOL _running;
  NSCondition* _stopCondition;

  /* Connection registry */
  NSMutableDictionary* _connections; /* connectionID → GSWWebSocketConnection */
  NSMutableDictionary* _keyIndex;    /* key → NSMutableArray of connections */
  NSLock* _registryLock;            /* protects _connections and _keyIndex */

  /* Safety limits (from GSWApplication+Defaults) */
  int _maxConnections;
  NSUInteger _maxMessageSize;
  NSUInteger _sendQueueMaxBytes;
  NSUInteger _sendQueueMaxMessages;
  NSTimeInterval _pingInterval;
  NSTimeInterval _pongTimeout;
  NSTimeInterval _idleTimeout;
  NSTimeInterval _maxLifetime;
  NSString* _allowedOrigins;

  /* Bus */
  id<GSWWebSocketBus> _bus;

  /* Connection counter */
  int _connectionCount;
  NSLock* _countLock;
}

/*
 * Create and start the manager. Called by GSWApplication.
 */
-(id)initWithApplication:(GSWApplication*)app;

/*
 * Start the I/O thread.
 */
-(void)start;

/*
 * Stop the I/O thread and drain all connections.
 */
-(void)stop;

-(BOOL)isRunning;

/*
 * Accept a new WebSocket connection. Called by the request handler
 * after the 101 response has been sent. Runs on the worker thread.
 *
 * The file handle is taken over from the worker thread: the manager
 * sets it non-blocking, clears SO_RCVTIMEO, and registers it with
 * the I/O run loop.
 *
 * Dispatches webSocketDidOpen: on the worker thread after registration.
 *
 * Returns the new GSWWebSocketConnection, or nil if the connection
 * limit has been reached.
 */
-(GSWWebSocketConnection*)acceptConnectionWithHandle:(NSFileHandle*)handle
                                             request:(GSWRequest*)request
                                            endpoint:(id)endpoint;

/*
 * Look up a connection by ID.
 */
-(GSWWebSocketConnection*)connectionWithID:(NSString*)connectionID;

/*
 * Look up connections by key (for bus delivery).
 */
-(NSArray*)connectionsForKey:(NSString*)key;

/*
 * Send a text message to all connections registered under the key.
 * Thread-safe.
 */
-(void)sendText:(NSString*)text toKey:(NSString*)key;

/*
 * Send a text message to a specific connection.
 * Thread-safe.
 */
-(void)sendText:(NSString*)text toConnection:(GSWWebSocketConnection*)connection;

/*
 * Send a text message to every connection except the given one.
 * Thread-safe.
 */
-(void)sendText:(NSString*)text exceptConnection:(GSWWebSocketConnection*)connection;

/*
 * Runtime overrides for the safety timers. The I/O thread re-reads
 * these from the application defaults on every poll, but a running
 * manager that was started before the defaults changed will keep
 * its cached values unless updated through these setters.
 */
-(void)setIdleTimeout:(NSTimeInterval)timeout;
-(void)setPongTimeout:(NSTimeInterval)timeout;

/*
 * Current connection count.
 */
-(int)connectionCount;

/*
 * Maximum connections allowed.
 */
-(int)maxConnections;

/*
 * Bus
 */
-(id<GSWWebSocketBus>)bus;
-(void)setBus:(id<GSWWebSocketBus>)bus;

/*
 * Called by connections when they need the manager's attention.
 * These run on the I/O thread.
 */
-(void)connectionDidRequestClose:(GSWWebSocketConnection*)connection
                           code:(int)code
                         reason:(NSString*)reason;
-(void)connectionDidReceiveClose:(GSWWebSocketConnection*)connection
                           code:(int)code
                         reason:(NSString*)reason;
-(void)connectionDidClose:(GSWWebSocketConnection*)connection;
-(void)connectionHasPendingWrite:(GSWWebSocketConnection*)connection;

/*
 * I/O thread entry point
 */
-(void)runIOThread;

@end

#endif // _GSWWebSocketManager_h__
