/** GSWWebSocketManager.m - <title>GSWeb: Class GSWWebSocketManager</title>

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

#include "config.h"

#include "GSWeb.h"

#import "GSWWebSocketManager.h"
#import "GSWWebSocketConnection.h"
#import "GSWWebSocketFrameCodec.h"
#import "GSWWebSocketEndpoint.h"
#import "GSWWebSocketBus.h"
#import "GSWApplication.h"
#import "GSWApplication+Defaults.h"
#import "GSWRequest.h"
#import "GSWConstants.h"
#import "GSWUtils.h"

#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <poll.h>

/*
 * The I/O thread uses poll() to watch all connections' file descriptors
 * for readability and writability. This avoids depending on dispatch_source
 * (not reliably available on all GNUstep/FreeBSD targets) and on
 * NSRunLoop descriptor watchers (API varies across platforms).
 *
 * The poll loop wakes up every _pollInterval seconds to check for
 * timeout conditions (idle, lifetime, pong timeout) even when no
 * I/O is pending.
 */

#define WS_POLL_INTERVAL 1.0  /* seconds */

//====================================================================
@implementation GSWWebSocketManager

-(id)initWithApplication:(GSWApplication*)app
{
  if (self=[super init]) {
    _app=app;
    _running=NO;
    _ioThread=nil;
    _ioRunLoop=nil;
    _stopCondition=[NSCondition new];
    _connections=[NSMutableDictionary new];
    _keyIndex=[NSMutableDictionary new];
    _registryLock=[NSLock new];
    _countLock=[NSLock new];
    _connectionCount=0;

    /* Read configuration from the application defaults */
    _maxConnections=[[app class] webSocketMaxConnections];
    _maxMessageSize=[[app class] webSocketMaxMessageSize];
    _sendQueueMaxBytes=[[app class] webSocketSendQueueMaxBytes];
    _sendQueueMaxMessages=[[app class] webSocketSendQueueMaxMessages];
    _pingInterval=[[app class] webSocketPingInterval];
    _pongTimeout=[[app class] webSocketPongTimeout];
    _idleTimeout=[[app class] webSocketIdleTimeout];
    _maxLifetime=[[app class] webSocketMaxLifetime];
    _allowedOrigins=[[app class] webSocketAllowedOrigins];

    /* Bus */
    {
      NSString* busClassName=[[app class] webSocketBusClassName];
      if (busClassName && [busClassName length]>0) {
        Class busClass=NSClassFromString(busClassName);
        if (busClass && [busClass conformsToProtocol:@protocol(GSWWebSocketBus)])
          _bus=[[busClass alloc] init];
      }
    }
  }
  return self;
}

-(void)dealloc
{
  [self stop];
  [_ioThread release];
  [_ioRunLoop release];
  [_stopCondition release];
  [_connections release];
  [_keyIndex release];
  [_registryLock release];
  [_countLock release];
  [_allowedOrigins release];
  [_bus release];
  [super dealloc];
}

-(void)start
{
  if (_running)
    return;

  _running=YES;

  RELEASE(_ioThread);
  _ioThread=[[NSThread alloc] initWithTarget:self
                                    selector:@selector(runIOThread)
                                      object:nil];
  [_ioThread setName:@"GSWWebSocketIO"];
  [_ioThread start];

  NSDebugMLLog(@"websocket", @"manager started (maxConns=%d, maxMsg=%lu, ping=%.1fs, idle=%.1fs, lifetime=%.1fs)",
               _maxConnections, (unsigned long)_maxMessageSize,
               _pingInterval, _idleTimeout, _maxLifetime);
}

-(void)stop
{
  if (!_running)
    return;

  _running=NO;

  /* Signal the I/O thread to stop */
  [_stopCondition lock];
  [_stopCondition broadcast];
  [_stopCondition unlock];

  /* Wait for the I/O thread to finish (unless stop was called from it) */
  if (_ioThread && [NSThread currentThread]!=_ioThread) {
    while (![_ioThread isFinished])
      [NSThread sleepForTimeInterval:0.05];
  }

  /* Close all remaining connections */
  {
    [_registryLock lock];
    NSArray* conns=[[_connections allValues] copy];
    [_registryLock unlock];
    {
      NSUInteger i;
      for (i=0; i<[conns count]; i++) {
        GSWWebSocketConnection* conn=[conns objectAtIndex:i];
        [conn closeWithCode:1001 reason:@"Going Away"];
      }
    }
    [conns release];
  }

  NSDebugMLLog(@"websocket", @"manager stopped");
}

-(BOOL)isRunning
{
  return _running;
}

/*
 * Accept a new WebSocket connection.
 * Called by the request handler after the 101 has been sent.
 * The file handle is taken over from the worker thread.
 */
-(GSWWebSocketConnection*)acceptConnectionWithHandle:(NSFileHandle*)handle
                                             request:(GSWRequest*)request
                                            endpoint:(id)endpoint
{
  GSWWebSocketConnection* conn;
  int fd;
  struct timeval tv;
  int flags;

  /* Check connection limit */
  [_countLock lock];
  if (_connectionCount>=_maxConnections) {
    [_countLock unlock];
    NSDebugMLLog(@"websocket", @"connection limit reached (%d), rejecting (current=%d)",
                 _maxConnections, _connectionCount);
    return nil;
  }
  _connectionCount++;
  [_countLock unlock];
  NSDebugMLLog(@"websocket", @"accepting connection (current=%d, max=%d)",
               _connectionCount, _maxConnections);

  /* Take over the file descriptor */
  fd=[handle fileDescriptor];

  /* Clear the read timeout (SO_RCVTIMEO was set to 900ms by the worker) */
  tv.tv_sec=0;
  tv.tv_usec=0;
  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

  /* Set non-blocking */
  flags=fcntl(fd, F_GETFL, 0);
  fcntl(fd, F_SETFL, flags|O_NONBLOCK);

  /* Create the connection */
  conn=[[GSWWebSocketConnection alloc] initWithManager:self
                                           fileHandle:handle
                                            request:request];
  [[conn _codec] setMaxMessageSize:_maxMessageSize];
  [conn setEndpoint:endpoint];

  /* Set send queue limits */
  [conn setSendQueueMaxBytes:_sendQueueMaxBytes];
  [conn setSendQueueMaxMessages:_sendQueueMaxMessages];

  /* Dispatch webSocketDidOpen: before registering the connection so the
     I/O thread doesn't start reading before the endpoint is ready. */
  if ([endpoint respondsToSelector:@selector(webSocketDidOpen:)])
    {
      [endpoint webSocketDidOpen:conn];
    }

  /* Register it. The manager retains the connection: the worker thread
     that called us will drop its reference when it returns, and the
     autorelease pool will drain it. Without this retain the connection
     is freed (dealloc → DESTROY(_endpoint), closeFile) while the I/O
     thread is still reading from its fd. connectionDidClose: releases
     this reference when the connection actually closes. */
  [conn retain];
  [_registryLock lock];
  [_connections setObject:conn forKey:[conn connectionID]];
  [_registryLock unlock];

  /* Register keys for bus delivery. addKey: mutates the connection's own
     _keys array; the manager must also insert the connection into
     _keyIndex under the registry lock so connectionsForKey: can find it. */
  if ([conn userID])
    {
      NSString* key=[NSString stringWithFormat:@"user:%@", [conn userID]];
      [conn addKey:key];
      [_registryLock lock];
      {
        NSMutableArray* conns=[_keyIndex objectForKey:key];
        if (!conns) {
          conns=[NSMutableArray array];
          [_keyIndex setObject:conns forKey:key];
        }
        [conns addObject:conn];
      }
      [_registryLock unlock];
    }

  NSDebugMLLog(@"websocket", @"accepted connection %@ (total=%d)",
               [conn connectionID], _connectionCount);

  return conn;
}

-(GSWWebSocketConnection*)connectionWithID:(NSString*)connectionID
{
  [_registryLock lock];
  {
    GSWWebSocketConnection* conn=[_connections objectForKey:connectionID];
    [_registryLock unlock];
    return conn;
  }
}

-(NSArray*)connectionsForKey:(NSString*)key
{
  [_registryLock lock];
  {
    NSArray* conns=[_keyIndex objectForKey:key];
    [_registryLock unlock];
    return conns?[[conns copy] autorelease]:nil;
  }
}

-(void)sendText:(NSString*)text toKey:(NSString*)key
{
  NSArray* conns;
  NSUInteger i;

  if (!text || !key)
    return;

  conns=[self connectionsForKey:key];
  if (conns) {
    for (i=0; i<[conns count]; i++) {
      GSWWebSocketConnection* conn=[conns objectAtIndex:i];
      [conn sendText:text];
    }
  }

  /* Also publish to the bus for other instances */
  if (_bus)
    [_bus publishText:text toKey:key];
}

-(void)sendText:(NSString*)text toConnection:(GSWWebSocketConnection*)connection
{
  if (connection && text)
    [connection sendText:text];
}

-(void)sendText:(NSString*)text exceptConnection:(GSWWebSocketConnection*)connection
{
  NSArray* conns;
  NSUInteger i;

  if (!text)
    return;

  [_registryLock lock];
  conns=[[_connections allValues] copy];
  [_registryLock unlock];
  for (i=0; i<[conns count]; i++) {
    GSWWebSocketConnection* conn=[conns objectAtIndex:i];
    if (conn!=connection) {
      [conn sendText:text];
    }
  }
  [conns release];

  /* Also publish to the bus for other instances */
  if (_bus)
    [_bus publishText:text toKey:@"broadcast"];
}

-(void)setIdleTimeout:(NSTimeInterval)timeout
{
  _idleTimeout=timeout;
}

-(void)setPongTimeout:(NSTimeInterval)timeout
{
  _pongTimeout=timeout;
}

-(int)connectionCount
{
  [_countLock lock];
  {
    int count=_connectionCount;
    [_countLock unlock];
    return count;
  }
}

-(int)maxConnections
{
  return _maxConnections;
}

-(id<GSWWebSocketBus>)bus { return _bus; }
-(void)setBus:(id<GSWWebSocketBus>)bus
{
  if (_bus!=bus) {
    [_bus release];
    _bus=[bus retain];
  }
}

/*
 * Called by connections (on the I/O thread)
 */
-(void)connectionDidRequestClose:(GSWWebSocketConnection*)connection
                           code:(int)code
                         reason:(NSString*)reason
{
  /* The connection has enqueued a close frame.
     The I/O loop will write it, then the connection will close itself. */
}

-(void)connectionDidReceiveClose:(GSWWebSocketConnection*)connection
                           code:(int)code
                         reason:(NSString*)reason
{
  /* The peer sent a close frame. The connection has echoed it.
     Wait for the echo to be written, then close. */
}

-(void)connectionDidClose:(GSWWebSocketConnection*)connection
{
  /* NB: do not name a local variable `id` here — it shadows the ObjC
     `id` type and breaks the RELEASE()/RETAIN() macros, which cast
     through (id). */
  NSString* connID=RETAIN([connection connectionID]);
  NSArray* keys=[connection keys];   /* a copy; released below */
  NSUInteger i;

  /* Remove from registry and key index under the registry lock */
  [_registryLock lock];
  [_connections removeObjectForKey:connID];
  for (i=0; i<[keys count]; i++) {
    NSString* key=[keys objectAtIndex:i];
    NSMutableArray* conns=[_keyIndex objectForKey:key];
    if (conns) {
      [conns removeObject:connection];
      if ([conns count]==0)
        [_keyIndex removeObjectForKey:key];
    }
  }
  [_registryLock unlock];
  DESTROY(keys);
  [_countLock lock];
  _connectionCount--;
  [_countLock unlock];

  /* The manager's retain (taken in acceptConnectionWithHandle:) is
     released here. The _connections and _keyIndex removals above
     dropped their references first, so this is the last one: the
     connection deallocs here (closing the fd, releasing the endpoint). */
  [connection release];

  /* NB: do NOT release the connection again. The removals from
     _connections and _keyIndex above already dropped those references.
     The [connection release] above is the manager's own retain. */

  NSDebugMLLog(@"websocket", @"connection %@ closed (total=%d)",
               connID, _connectionCount);
  RELEASE(connID);
}

-(void)connectionHasPendingWrite:(GSWWebSocketConnection*)connection
{
  /* The I/O loop will pick this up on the next poll iteration.
     We could also interrupt the poll to wake up immediately,
     but for v1 the 1-second poll interval is acceptable. */
}

/*
 * I/O thread entry point.
 * Uses poll() to watch all connections' file descriptors.
 */
-(void)runIOThread
{
  NSAutoreleasePool* pool;
  struct pollfd* fds;
  int nfds;
  int i;
  BOOL shouldStop;
  NSTimeInterval now;
  NSTimeInterval pollTimeout;

  pool=[NSAutoreleasePool new];

  NSDebugMLLog(@"websocket", @"I/O thread started");

  while (_running) {
    /*
     * Take ONE snapshot of the connection registry per loop iteration and
     * hold it for the whole iteration: building the pollfd array, the
     * timeout/ping pass, and the dispatch after poll() returns all use
     * this same array. The snapshot is an immutable copy, so later
     * mutations of _connections (accepts on worker threads, removals
     * from connectionDidClose:) cannot disturb it.
     *
     * Each connection is retained into dispatchConns for the duration of
     * the dispatch pass: handleRead can close a connection, and
     * connectionDidClose: then releases it. The retained copy in
     * dispatchConns keeps it alive until the dispatch loop is done with
     * it, preventing a use-after-free.
     */
    [_registryLock lock];
    NSArray* conns=[[_connections allValues] copy];
    [_registryLock unlock];
    nfds=[conns count];

    if (nfds>0) {
      fds=calloc(nfds, sizeof(struct pollfd));
    }
    else
      fds=NULL;

    /* Build the pollfd array from the snapshot */
    for (i=0; i<nfds; i++) {
      GSWWebSocketConnection* conn=[conns objectAtIndex:i];
      int events=POLLRDNORM; /* readable */
      if ([conn sendQueueCount]>0)
        events|=POLLOUT; /* writable */
      fds[i].fd=[conn fileDescriptor];
      fds[i].events=events;
      fds[i].revents=0;
    }

    /* Calculate poll timeout: the shortest of the timer intervals */
    now=GSWTime_floatSec(GSWTime_now());
    pollTimeout=WS_POLL_INTERVAL;

    for (i=0; i<nfds; i++) {
      GSWWebSocketConnection* conn=[conns objectAtIndex:i];
      NSTimeInterval elapsed;

      /* Pong timeout */
      if ([conn awaitingPong]) {
        elapsed=now-[conn lastPingTime];
        if (elapsed>_pongTimeout) {
          /* Pong timeout - close */
          [conn closeWithCode:1011 reason:@"Internal Error"];
          continue;
        }
        pollTimeout=MIN(pollTimeout, _pongTimeout-elapsed);
      }

      /* Idle timeout */
      elapsed=now-[conn lastActivityTime];
      if (elapsed>_idleTimeout) {
        [conn closeWithCode:1000 reason:@"Idle Timeout"];
        continue;
      }
      pollTimeout=MIN(pollTimeout, _idleTimeout-elapsed);

      /* Max lifetime */
      elapsed=now-[conn connectTime];
      if (elapsed>_maxLifetime) {
        [conn closeWithCode:1001 reason:@"Max Lifetime"];
        continue;
      }
      pollTimeout=MIN(pollTimeout, _maxLifetime-elapsed);

      /* Send ping if it's time */
      if ([conn isOpen] && [conn lastPingTime]>0 &&
          now-[conn lastPingTime]>_pingInterval) {
        {
          NSData* ping=[[conn _codec] encodePing:nil];
          /* _enqueueRaw: expects the lock to be held. Lock, enqueue,
             unlock. The setter methods lock themselves, so call them
             outside the lock. */
          [conn lock];
          [conn _enqueueRaw:ping];
          [conn unlock];
          [conn setLastPingTime:now];
          [conn setAwaitingPong:YES];
        }
      }
      else if ([conn isOpen] && [conn lastPingTime]==0 &&
               _pingInterval>0) {
        /* First ping */
        [conn setLastPingTime:now];
        [conn setAwaitingPong:NO];
      }
    }

    if (pollTimeout<0.1)
      pollTimeout=0.1;

    /* Poll */
    if (nfds>0) {
      int ret;
      int timeoutMs=(int)(pollTimeout*1000);

      ret=poll(fds, nfds, timeoutMs);
      if (ret>0) {
        /* Retain every connection for the duration of dispatch. fds[i]
           was built from conns[i] in the same loop above, so the
           retained array is parallel to the pollfd array by index —
           no fd comparison, no placeholder needed. */
        NSMutableArray* dispatchConns=[NSMutableArray arrayWithCapacity:nfds];
        for (i=0; i<nfds; i++) {
          [dispatchConns addObject:[conns[i] retain]];
        }

        for (i=0; i<nfds; i++) {
          GSWWebSocketConnection* conn=[dispatchConns objectAtIndex:i];

          if (fds[i].revents&POLLRDNORM)
            [conn handleRead];
          if (fds[i].revents&POLLOUT)
            [conn handleWrite];
          if (fds[i].revents&(POLLERR|POLLHUP|POLLNVAL))
            [conn close];
        }
        [dispatchConns release];
      }
      free(fds);
    }
    else {
      /* No connections - just sleep */
      [NSThread sleepForTimeInterval:pollTimeout];
    }

    [conns release];

    /* Check for stop signal. _running is only ever cleared from
       another thread via -stop, so we just read it under the lock;
       no waiting here (that would stall the poll loop). */
    [_stopCondition lock];
    shouldStop=!_running;
    [_stopCondition unlock];

    if (shouldStop)
      break;

    [pool drain];
    pool=[NSAutoreleasePool new];
  }

  [pool drain];

  NSDebugMLLog(@"websocket", @"I/O thread finished");
}

-(NSString*)description
{
  return [NSString stringWithFormat:@"<GSWWebSocketManager running=%d connections=%d max=%d>",
          (int)_running, _connectionCount, _maxConnections];
}

@end
