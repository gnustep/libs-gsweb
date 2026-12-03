/** GSWWebSocketConnection.h - <title>GSWeb: Class GSWWebSocketConnection</title>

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

#ifndef _GSWWebSocketConnection_h__
#define _GSWWebSocketConnection_h__

#include "GSWWebSocketFrameCodec.h"	/* for GSWWebSocketOpcode */

@class GSWRequest;
@class GSWWebSocketManager;
@class NSFileHandle;

/*
 * Connection states
 */
typedef enum {
  GSWWebSocketState_Open,
  GSWWebSocketState_Closing,
  GSWWebSocketState_Closed
} GSWWebSocketState;

/*
 * GSWWebSocketConnection represents one WebSocket connection (one socket).
 * Owned by the GSWWebSocketManager. One per socket.
 *
 * The public API (sendText:, sendData:, closeWithCode:reason:) is
 * thread-safe: callable from any thread. The manager serializes all
 * writes from its I/O thread.
 *
 * Endpoints must not retain the connection in a way that outlives the
 * socket. The connection is destroyed when the socket closes.
 */
@interface GSWWebSocketConnection : NSObject
{
  /* Identity */
  NSString* _connectionID;
  NSString* _userID;
  NSString* _subprotocol;

  /* Socket */
  NSFileHandle* _fileHandle;
  int _fileDescriptor;

  /* Handshake request (so the endpoint can read since, query, cookies) */
  GSWRequest* _handshakeRequest;

  /* Endpoint (strong — created per connection, destroyed on close) */
  id _endpoint;

  /* Codec */
  GSWWebSocketFrameCodec* _codec;

  /* State */
  GSWWebSocketState _state;

  /* Close code/reason recorded when the close begins. */
  int _closeCode;
  NSString* _closeReason;

  /* Send queue (bounded) */
  NSMutableArray* _sendQueue;
  NSUInteger _sendQueueBytes;
  NSUInteger _sendQueueMaxBytes;
  NSUInteger _sendQueueMaxMessages;

  /* Timing */
  NSTimeInterval _connectTime;
  NSTimeInterval _lastActivityTime;
  NSTimeInterval _lastPingTime;
  BOOL _awaitingPong;

  /* Manager back-reference (weak — the manager owns us) */
  GSWWebSocketManager* _manager;

  /* Keys for bus delivery (e.g. @"user:42") */
  NSMutableArray* _keys;

  /* Guards state, the send queue, and timing fields.
     Not held across fd close: the I/O thread is the sole closer. */
  NSLock* _lock;
}

/*
 * Create a connection. The manager typically creates this.
 */
-(id)initWithManager:(GSWWebSocketManager*)manager
          fileHandle:(NSFileHandle*)handle
            request:(GSWRequest*)request;

/*
 * Identity
 */
-(NSString*)connectionID;
-(void)setUserID:(NSString*)userID;
-(NSString*)userID;
-(void)setSubprotocol:(NSString*)subprotocol;
-(NSString*)subprotocol;

/*
 * Socket
 */
-(NSFileHandle*)fileHandle;
-(int)fileDescriptor;
-(void)setFileDescriptor:(int)fd;

/*
 * Handshake request
 */
-(GSWRequest*)handshakeRequest;

/*
 * Manager back-reference (the manager owns us)
 */
-(GSWWebSocketManager*)manager;

/*
 * Endpoint
 */
-(id)endpoint;
-(void)setEndpoint:(id)endpoint;

/*
 * State
 */
-(GSWWebSocketState)state;
-(BOOL)isOpen;
-(BOOL)isClosing;
-(BOOL)isClosed;

/*
 * The close code and reason the connection is currently closing with,
 * or 0/nil if the connection is not in the Closing state.
 * Read this before webSocket:closeCode:reason: fires, or in
 * webSocketDidClose:, if the endpoint needs the real close reason
 * instead of the generic 1000 the final close reports.
 */
-(int)closeCode;
-(NSString*)closeReason;

/*
 * Thread-safe public API — callable from any thread.
 */
-(void)sendText:(NSString*)text;
-(void)sendData:(NSData*)data;
-(void)closeWithCode:(int)code reason:(NSString*)reason;

/*
 * Keys for bus delivery
 */
-(void)addKey:(NSString*)key;
-(void)removeKey:(NSString*)key;
-(NSArray*)keys;

/*
 * Timing
 */
-(NSTimeInterval)connectTime;
-(NSTimeInterval)lastActivityTime;
-(void)setLastActivityTime:(NSTimeInterval)time;
-(BOOL)awaitingPong;
-(void)setAwaitingPong:(BOOL)flag;
-(NSTimeInterval)lastPingTime;
-(void)setLastPingTime:(NSTimeInterval)time;

/*
 * Send queue management (called from the I/O thread)
 */
-(NSUInteger)sendQueueCount;
-(NSUInteger)sendQueueBytes;
-(BOOL)sendQueueFull;
-(void)dequeueSend;
-(void)setSendQueueMaxBytes:(NSUInteger)bytes;
-(void)setSendQueueMaxMessages:(NSUInteger)count;
-(GSWWebSocketFrameCodec*)_codec;

/*
 * Called by the manager when the socket is readable/writable.
 * These run on the I/O thread.
 */
-(void)handleRead;
-(void)handleWrite;

/*
 * Called by the manager to close the connection. Runs on the I/O thread.
 */
-(void)close;

/*
 * Internal API used by GSWWebSocketManager and this class itself.
 * Not part of the supported endpoint surface.
 */

/* Encode `data` with the given opcode and queue the resulting frame(s).
   Thread-safe: acquires the connection lock. Silently drops the data if
   the connection is already closed. */
-(void)_enqueueData:(NSData*)data opcode:(GSWWebSocketOpcode)opcode;

/* Queue already-encoded bytes without re-encoding. Callers must hold the
   connection lock. Returns YES if the queue was full and the frame was
   dropped (the lock is still held on return — the caller must unlock and
   then call closeWithCode: itself). Returns NO on success or when the frame
   was dropped for other reasons (nil frame, closed state) — in those cases
   the lock has already been released.
   Lock discipline: the lock is released before the manager callback
   (connectionHasPendingWrite:) runs, then re-acquired before returning.
   On the queue-full path the lock is NOT released — it stays held.
   On early-return paths (nil frame, closed state) the lock is released. */
-(BOOL)_enqueueRaw:(NSData*)frame;

/* Lock/unlock the connection lock. Used by the manager to call _enqueueRaw:
   and the locked setters atomically. */
-(void)lock;
-(void)unlock;

@end

#endif // _GSWWebSocketConnection_h__
