/** GSWWebSocketConnection.m - <title>GSWeb: Class GSWWebSocketConnection</title>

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

#import "GSWWebSocketConnection.h"
#import "GSWWebSocketManager.h"
#import "GSWWebSocketFrameCodec.h"
#import "GSWWebSocketEndpoint.h"
#import "GSWRequest.h"
#import "GSWConstants.h"
#import "GSWUtils.h"

#include <fcntl.h>
#include <unistd.h>
#include <string.h>

/* Read buffer size for socket reads */
#define WS_READ_BUFFER_SIZE 65536

//====================================================================
@implementation GSWWebSocketConnection
-(id)initWithManager:(GSWWebSocketManager*)manager
          fileHandle:(NSFileHandle*)handle
            request:(GSWRequest*)request
{
  if (self=[super init]) {
    _manager=manager;               /* weak: the manager owns us */
    ASSIGN(_fileHandle,handle);     /* we own the socket from here on;
                                       releasing it in dealloc closes the fd */
    _fileDescriptor=[handle fileDescriptor];
    ASSIGN(_handshakeRequest,request);
    _state=GSWWebSocketState_Open;
    _connectTime=GSWTime_floatSec(GSWTime_now());
    _lastActivityTime=_connectTime;
    _lastPingTime=0;
    _awaitingPong=NO;
    ASSIGN(_sendQueue,[NSMutableArray array]);
    _sendQueueBytes=0;
    _sendQueueMaxBytes=1024*1024;
    _sendQueueMaxMessages=1000;
    ASSIGN(_keys,[NSMutableArray array]);
    _codec=[[GSWWebSocketFrameCodec alloc] initWithMaxMessageSize:1024*1024];
    _lock=[[NSLock alloc] init];
    ASSIGN(_connectionID,([NSString stringWithFormat:@"%p", self]));
  }
  return self;
}

-(void)dealloc
{
  DESTROY(_connectionID);
  DESTROY(_userID);
  DESTROY(_subprotocol);
  /* We own the handle from handover. Closing it here (idempotent:
     GSFileHandle.closeFile sets its descriptor to -1 and no-ops on a
     second call) releases the fd if -close did not already do so. */
  if (_fileHandle!=nil)
    {
      [_fileHandle closeFile];
    }
  DESTROY(_fileHandle);
  DESTROY(_handshakeRequest);
  DESTROY(_endpoint);
  DESTROY(_codec);
  DESTROY(_sendQueue);
  DESTROY(_keys);
  DESTROY(_lock);
  [super dealloc];
}

/*
 * Identity
 */
-(NSString*)connectionID { return _connectionID; }

-(void)setUserID:(NSString*)userID
{
  if (_userID!=userID) {
    [_userID release];
    _userID=[userID retain];
  }
}
-(NSString*)userID { return _userID; }

-(void)setSubprotocol:(NSString*)subprotocol
{
  if (_subprotocol!=subprotocol) {
    [_subprotocol release];
    _subprotocol=[subprotocol retain];
  }
}
-(NSString*)subprotocol { return _subprotocol; }

/*
 * Socket
 */
-(NSFileHandle*)fileHandle { return _fileHandle; }
-(int)fileDescriptor { return _fileDescriptor; }
-(void)setFileDescriptor:(int)fd { _fileDescriptor=fd; }

/*
 * Handshake request
 */
-(GSWRequest*)handshakeRequest { return _handshakeRequest; }

/*
 * Manager back-reference
 */
-(GSWWebSocketManager*)manager { return _manager; }

/*
 * Endpoint
 */
-(id)endpoint { return _endpoint; }
-(void)setEndpoint:(id)endpoint
{
  if (_endpoint!=endpoint) {
    [_endpoint release];
    _endpoint=[endpoint retain];
  }
}

/*
 * State
 */
-(int)closeCode
{
  [_lock lock];
  {
    int code=_closeCode;
    [_lock unlock];
    return code;
  }
}

-(NSString*)closeReason
{
  [_lock lock];
  {
    NSString* reason=[_closeReason copy];
    [_lock unlock];
    return reason;
  }
}

-(GSWWebSocketState)state
{
  [_lock lock];
  {
    GSWWebSocketState s=_state;
    [_lock unlock];
    return s;
  }
}
-(BOOL)isOpen
{
  [_lock lock];
  {
    BOOL v=(_state==GSWWebSocketState_Open);
    [_lock unlock];
    return v;
  }
}
-(BOOL)isClosing
{
  [_lock lock];
  {
    BOOL v=(_state==GSWWebSocketState_Closing);
    [_lock unlock];
    return v;
  }
}
-(BOOL)isClosed
{
  [_lock lock];
  {
    BOOL v=(_state==GSWWebSocketState_Closed);
    [_lock unlock];
    return v;
  }
}

/*
 * Thread-safe public API
 */
-(void)sendText:(NSString*)text
{
  NSData* data;
  if (!text)
    return;
  data=[text dataUsingEncoding:NSUTF8StringEncoding];
  [self _enqueueData:data opcode:GSWWebSocketOpcode_Text];
}

-(void)sendData:(NSData*)data
{
  if (!data)
    return;
  [self _enqueueData:data opcode:GSWWebSocketOpcode_Binary];
}

-(void)closeWithCode:(int)code reason:(NSString*)reason
{
  if (_state==GSWWebSocketState_Closed)
    return;

  [_lock lock];
  if (_state==GSWWebSocketState_Closed) {
    [_lock unlock];
    return;
  }
  if (_state==GSWWebSocketState_Closing) {
    /* Already closing - do not enqueue another close frame */
    [_lock unlock];
    return;
  }

  _state=GSWWebSocketState_Closing;
  _closeCode=code;
  if (_closeReason!=reason)
    {
      DESTROY(_closeReason);
      ASSIGN(_closeReason,[reason copy]);
    }

  NSData* closeFrame=[_codec encodeCloseWithCode:code reason:reason];
  /* The close frame is always non-nil and non-empty, and the state is
     Closing (not Closed), so _enqueueRaw: will never take the early-return
     paths. It will either re-acquire the lock (normal) or leave it held
     (queue-full). In both cases the lock is held on return. */
  BOOL queueFull=[self _enqueueRaw:closeFrame];
  [_lock unlock];
  if (queueFull) {
    /* Queue full - the close frame was dropped. The I/O thread will
       complete the close when it drains the queue. */
  }

  /*
   * Do NOT call [self close] here. The I/O thread will complete
   * the close (close the fd, notify the endpoint, tell the manager)
   * when it detects that the send queue is empty and the state is
   * Closing. This ensures the fd is only closed from the I/O thread.
   */
}

/*
 * Internal: enqueue a message for sending.
 * Called from any thread; the manager's I/O thread drains the queue.
 */
-(void)_enqueueData:(NSData*)data opcode:(GSWWebSocketOpcode)opcode
{
  if (!data)
    return;

  [_lock lock];
  if (_state!=GSWWebSocketState_Open && _state!=GSWWebSocketState_Closing) {
    [_lock unlock];
    return;
  }

  NSData* message=[_codec _encodeMessageWithOpcode:opcode data:data];
  BOOL queueFull=[self _enqueueRaw:message];
  /* The message is always non-nil and non-empty, and the state is
     Open or Closing (checked above), so _enqueueRaw: will never take
     the early-return paths. It will either re-acquire the lock (normal)
     or leave it held (queue-full). In both cases the lock is held on
     return, so we can unlock unconditionally. */
  [_lock unlock];

  /* If the queue was full, _enqueueRaw: dropped the frame. Close the
     connection: the I/O thread will drain the queue and complete the close. */
  if (queueFull) {
    [self closeWithCode:1013 reason:@"Try Again Later"];
  }
}

-(BOOL)_enqueueRaw:(NSData*)frame
{
  /*
   * Called from within a locked section (by _enqueueData or
   * closeWithCode:reason:). Returns YES if the queue was full and the
   * frame was dropped (lock still held on return); returns NO otherwise.
   *
   * Lock discipline:
   *   - Nil frame or closed state: the lock is released before returning.
   *   - Queue full: the lock is NOT released — it stays held on return.
   *   - Normal path: the lock is released, the manager is notified, and
   *     the lock is re-acquired before returning. Callers can safely
   *     continue using the locked section.
   *
   * In all cases, the caller must unlock exactly once after the call.
   * The lock is either held (queue-full) or already released (early returns).
   */

  if (!frame || [frame length]==0) {
    [_lock unlock];
    return NO;
  }
  if (_state==GSWWebSocketState_Closed) {
    [_lock unlock];
    return NO;
  }

  /* Check queue limits. If full, return with the lock still held; the
     caller will unlock and then call closeWithCode: itself. */
  if (_sendQueueBytes+[frame length]>_sendQueueMaxBytes ||
      [_sendQueue count]+1>_sendQueueMaxMessages) {
    NSDebugMLLog(@"websocket", @"send queue full for connection %@ (%lu bytes, %lu messages)",
                  _connectionID, (unsigned long)_sendQueueBytes, (unsigned long)[_sendQueue count]);
    return YES; /* queue full - lock still held */
  }

  [_sendQueue addObject:frame];
  _sendQueueBytes+=[frame length];

  /* Unlock before notifying the manager, then re-lock for the caller.
     The manager callback must not run while _lock is held: it can
     re-enter this connection (e.g. via sendText: on another thread)
     and deadlock on _lock. */
  [_lock unlock];
  if (_manager) {
    [_manager connectionHasPendingWrite:self];
  }
  [_lock lock];
  return NO; /* normal path - lock re-acquired */
}

/*
 * Lock/unlock the connection lock. Used by the manager.
 */
-(void)lock
{
  [_lock lock];
}

-(void)unlock
{
  [_lock unlock];
}

/*
 * Keys for bus delivery
 */
-(void)addKey:(NSString*)key
{
  if (!key)
    return;

  [_lock lock];
  {
    if (![_keys containsObject:key])
      [_keys addObject:key];
  }
  [_lock unlock];
}

-(void)removeKey:(NSString*)key
{
  [_lock lock];
  {
    [_keys removeObject:key];
  }
  [_lock unlock];
}

-(NSArray*)keys
{
  return [_keys copy];
}

/*
 * Timing
 */
-(NSTimeInterval)connectTime
{
  [_lock lock];
  {
    NSTimeInterval t=_connectTime;
    [_lock unlock];
    return t;
  }
}
-(NSTimeInterval)lastActivityTime
{
  [_lock lock];
  {
    NSTimeInterval t=_lastActivityTime;
    [_lock unlock];
    return t;
  }
}
-(void)setLastActivityTime:(NSTimeInterval)time
{
  [_lock lock];
  {
    _lastActivityTime=time;
    [_lock unlock];
  }
}
-(BOOL)awaitingPong
{
  [_lock lock];
  {
    BOOL v=_awaitingPong;
    [_lock unlock];
    return v;
  }
}
-(void)setAwaitingPong:(BOOL)flag
{
  [_lock lock];
  {
    _awaitingPong=flag;
    [_lock unlock];
  }
}
-(NSTimeInterval)lastPingTime
{
  [_lock lock];
  {
    NSTimeInterval t=_lastPingTime;
    [_lock unlock];
    return t;
  }
}
-(void)setLastPingTime:(NSTimeInterval)time
{
  [_lock lock];
  {
    _lastPingTime=time;
    [_lock unlock];
  }
}

/*
 * Send queue management (called from the I/O thread)
 */
-(NSUInteger)sendQueueCount
{
  [_lock lock];
  {
    NSUInteger count=[_sendQueue count];
    [_lock unlock];
    return count;
  }
}
-(NSUInteger)sendQueueBytes
{
  [_lock lock];
  {
    NSUInteger bytes=_sendQueueBytes;
    [_lock unlock];
    return bytes;
  }
}
-(BOOL)sendQueueFull
{
  /*
   * Called from within a locked section (_enqueueRaw).
   * Do NOT lock here.
   */
  return (_sendQueueBytes>=_sendQueueMaxBytes ||
          [_sendQueue count]>=_sendQueueMaxMessages);
}

-(void)dequeueSend
{
  /*
   * Called from within a locked section. The caller must hold _lock.
   * This is a convenience method for external callers that need to
   * drain the queue under the lock.
   */
  if ([_sendQueue count]>0) {
    NSData* data=[_sendQueue objectAtIndex:0];
    [_sendQueue removeObjectAtIndex:0];
    _sendQueueBytes-=[data length];
  }
}

-(void)setSendQueueMaxBytes:(NSUInteger)bytes
{
  _sendQueueMaxBytes=bytes;
}

-(void)setSendQueueMaxMessages:(NSUInteger)count
{
  _sendQueueMaxMessages=count;
}

-(GSWWebSocketFrameCodec*)_codec
{
  return _codec;
}

/*
 * Called by the manager when the socket is readable.
 * Runs on the I/O thread.
 */
-(void)handleRead
{
  unsigned char buf[WS_READ_BUFFER_SIZE];
  ssize_t n;
  NSArray* frames;


  /*
   * Called from the I/O thread only. Check the state atomically.
   */
  [_lock lock];
  {
    if (_state==GSWWebSocketState_Closed) {
      [_lock unlock];
      return;
    }
  }
  [_lock unlock];

  n=read(_fileDescriptor, buf, sizeof(buf));
  if (n<0) {
    if (errno==EAGAIN || errno==EWOULDBLOCK)
      return; /* Would block - not ready yet */
    /* Real error */
    NSDebugMLLog(@"websocket", @"read error on connection %@: %s",
                  _connectionID, strerror(errno));
    [self close];
    return;
  }
  if (n==0) {
    /* Peer closed the connection */
    NSDebugMLLog(@"websocket", @"peer closed connection %@", _connectionID);
    [self close];
    return;
  }

  [self setLastActivityTime:GSWTime_floatSec(GSWTime_now())];

  frames=[_codec decodeBytes:[NSData dataWithBytes:buf length:n]];
  if (!frames) {
    /* Protocol error (size violation) */
    [self closeWithCode:1009 reason:@"Message Too Big"];
    return;
  }

  /* Process each decoded frame */
  {
    NSUInteger i;
    for (i=0; i<[frames count]; i++) {
      GSWWebSocketFrame* frame=[frames objectAtIndex:i];
      [self _processFrame:frame];
    }
  }
}

/*
 * Process a single decoded frame. Runs on the I/O thread.
 */
-(void)_processFrame:(GSWWebSocketFrame*)frame
{
  GSWWebSocketOpcode opcode=[frame opcode];
  NSData* payload=[frame payload];

  /*
   * Called from the I/O thread only. Check the state atomically.
   */
  [_lock lock];
  {
    if (_state==GSWWebSocketState_Closed) {
      [_lock unlock];
      return;
    }
  }
  [_lock unlock];

  switch (opcode) {
    case GSWWebSocketOpcode_Text:
      if ([_endpoint respondsToSelector:@selector(webSocket:didReceiveText:)]) {
        NSString* text=[[NSString alloc] initWithData:payload encoding:NSUTF8StringEncoding];
        if (text) {
          [_endpoint webSocket:self didReceiveText:text];
          [text release];
        }
        else {
          /* Invalid UTF-8 - protocol error */
          [self closeWithCode:1007 reason:@"Invalid UTF-8"];
        }
      }
      break;

    case GSWWebSocketOpcode_Binary:
      if ([_endpoint respondsToSelector:@selector(webSocket:didReceiveData:)])
        [_endpoint webSocket:self didReceiveData:payload];
      break;

    case GSWWebSocketOpcode_Ping:
      /* Auto-pong */
      {
        NSData* pong=[_codec encodePong:payload];
        [_lock lock];
        /* The pong frame is always non-nil and non-empty, and the state
           is Open (checked at the top), so _enqueueRaw: will never take
           the early-return paths. It will either re-acquire the lock
           (normal) or leave it held (queue-full). In both cases the lock
           is held on return. */
        [self _enqueueRaw:pong];
        [_lock unlock];
      }
      if ([_endpoint respondsToSelector:@selector(webSocket:didReceivePing:)])
        [_endpoint webSocket:self didReceivePing:payload];
      break;

    case GSWWebSocketOpcode_Pong:
      [self setAwaitingPong:NO];
      break;

    case GSWWebSocketOpcode_Close:
      {
        int code=1000;
        NSString* reason=nil;
        if ([payload length]>=2) {
          const unsigned char* p=[payload bytes];
          code=(p[0]<<8)|p[1];
          if ([payload length]>2)
            reason=[[NSString alloc] initWithBytes:[payload bytes]+2
                                           length:[payload length]-2
                                          encoding:NSUTF8StringEncoding];
        }
        /* Echo the close frame back */
        [_lock lock];
        if (_state==GSWWebSocketState_Open) {
          _state=GSWWebSocketState_Closing;
          NSData* closeFrame=[_codec encodeCloseWithCode:code reason:reason];
          /* The close frame is always non-nil and non-empty, and the
             state is Open (just set to Closing), so _enqueueRaw: will
             never take the early-return paths. It will either re-acquire
             the lock (normal) or leave it held (queue-full). In both cases
             the lock is held on return. */
          [self _enqueueRaw:closeFrame];
        }
        [_lock unlock];
        if (reason)
          [reason release];
        /* The manager will complete the close */
        [_manager connectionDidReceiveClose:self code:code reason:reason];
      }
      break;

    case GSWWebSocketOpcode_Continue:
      /* Should not appear after reassembly - ignore */
      break;
  }
}

/*
 * Called by the manager when the socket is writable.
 * Runs on the I/O thread.
 */
-(void)handleWrite
{
  /*
   * Called from the I/O thread only.
   *
   * All _sendQueue access must happen under _lock: other threads
   * (endpoints via sendText:) mutate the queue concurrently. Reading
   * the array without the lock races with addObject: and can observe
   * a transiently NULL internal storage pointer, crashing the process.
   */
  [_lock lock];
  {
    if (_state==GSWWebSocketState_Closed) {
      [_lock unlock];
      return;
    }

    while ([_sendQueue count]>0) {
      NSData* data=[_sendQueue objectAtIndex:0];
      const unsigned char* bytes=[data bytes];
      NSUInteger len=[data length];
      NSUInteger written=0;
      ssize_t n;

      while (written<len) {
        n=write(_fileDescriptor, bytes+written, len-written);
        if (n<0) {
          if (errno==EAGAIN || errno==EWOULDBLOCK)
            break; /* Would block - wait for next write readiness */
          /* Real error */
          NSDebugMLLog(@"websocket", @"write error on connection %@: %s",
                        _connectionID, strerror(errno));
          [_lock unlock];
          [self close];
          return;
        }
        if (n==0)
          break;
        written+=(NSUInteger)n;
      }

      if (written==len) {
        /* Full write - dequeue */
        [_sendQueue removeObjectAtIndex:0];
        _sendQueueBytes-=(NSUInteger)len;
      }
      else if (written>0) {
        /* Partial write - keep the remaining bytes at the front */
        NSData* remaining=[data subdataWithRange:NSMakeRange(written, len-written)];
        [_sendQueue removeObjectAtIndex:0];
        [_sendQueue insertObject:remaining atIndex:0];
        _sendQueueBytes-=(NSUInteger)written;
        [_lock unlock];
        return; /* Wait for more write readiness */
      }
      else {
        /* Nothing written (EAGAIN) - wait for next write readiness */
        [_lock unlock];
        return;
      }
    }

    /* Queue empty - if we're closing, complete the close.
       Call -close outside the lock: it takes the lock itself. */
    if (_state==GSWWebSocketState_Closing) {
      [_lock unlock];
      [self close];
    }
    else {
      [_lock unlock];
    }
  }
}

/*
 * Close the connection. Called from the I/O thread.
 */
-(void)close
{
  /*
   * Called from the I/O thread only. The I/O thread is the only
   * thread that closes the fd, so no lock is needed for the fd
   * close. However, we do need to check the state atomically.
   */
  [_lock lock];
  {
    if (_state==GSWWebSocketState_Closed) {
      [_lock unlock];
      return;
    }
    _state=GSWWebSocketState_Closed;
  }
  [_lock unlock];

  /* Notify the endpoint with the real close code/reason recorded when
     the close began. */
  if (_endpoint &&
      [_endpoint respondsToSelector:@selector(webSocket:closeCode:reason:)]) {
    int code=_closeCode;
    NSString* reason=[_closeReason copy];
    if (code==0) {
      code=1000;
    }
    [_endpoint webSocket:self closeCode:code reason:reason];
    DESTROY(reason);
  }

  /* Close the socket through the file handle. GSFileHandle.closeFile is
     idempotent (it sets its descriptor to -1 and returns early on a
     second call), so dealloc closing the same handle later is safe, and
     we never close a stale descriptor number by hand. */
  if (_fileHandle!=nil) {
    [_fileHandle closeFile];
  }
  _fileDescriptor=-1;

  /* Tell the manager to remove us (which releases us) */
  [_manager connectionDidClose:self];
}

-(NSString*)description
{
  [_lock lock];
  {
    NSString* result=[NSString stringWithFormat:
              @"<GSWWebSocketConnection %@ user=%@ state=%s queue=%lu>",
              _connectionID,
              _userID,
              (_state==GSWWebSocketState_Open)? "open":
              (_state==GSWWebSocketState_Closing)? "closing": "closed",
              (unsigned long)[_sendQueue count]];
    [_lock unlock];
    return result;
  }
}

@end
