/** Chat.m - <title>GSWeb Testing: Class Chat</title>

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

#import "Chat.h"

/*
 * Maximum number of messages remembered for late-joining clients.
 * Messages are addressed by a monotonically increasing sequence number;
 * a client resuming with ?since=<seq> receives everything newer.
 */
#define CHAT_HISTORY_SIZE 64

@implementation Chat

-(id)init
{
  if (self=[super init]) {
    _lock=[[NSLock alloc] init];
    ASSIGN(_history, [NSMutableArray arrayWithCapacity:CHAT_HISTORY_SIZE]);
    _historyCount=0;
    _historyHead=0;
  }
  return self;
}

-(void)dealloc
{
  [_lock release];
  [_history release];
  [super dealloc];
}

/*
 * Store a message in the ring buffer and broadcast it to all
 * connections except the sender.
 */
-(void)recordAndBroadcast:(NSString*)message from:(GSWWebSocketConnection*)connection
{
  NSUInteger seq;
  NSString* broadcast;

  [_lock lock];
  seq=_historyCount;
  if (_historyCount<CHAT_HISTORY_SIZE) {
    [_history addObject:message];
    _historyCount++;
  }
  else {
    /* Overwrite the oldest entry */
    [_history replaceObjectAtIndex:_historyHead withObject:message];
    _historyHead=(_historyHead+1)%CHAT_HISTORY_SIZE;
  }
  [_lock unlock];

  broadcast=[NSString stringWithFormat:@"[seq %lu] %@",
            (unsigned long)seq, message];

  /* Broadcast to every other open connection */
  [[connection manager] sendText:broadcast
              exceptConnection:connection];
}

/*
 * Replay history entries with sequence numbers greater than `since`
 * to the given connection.
 */
-(void)replaySince:(NSUInteger)since to:(GSWWebSocketConnection*)connection
{
  NSUInteger start;
  NSUInteger i;

  [_lock lock];
  if (_historyCount<CHAT_HISTORY_SIZE)
    start=0;
  else
    start=_historyHead;
  for (i=0; i<_historyCount; i++) {
    NSUInteger seq=start+i;
    if (seq>since) {
      NSString* entry=[_history objectAtIndex:(start+i)%CHAT_HISTORY_SIZE];
      [connection sendText:[NSString stringWithFormat:@"[seq %lu] %@",
                            (unsigned long)seq, entry]];
    }
  }
  [_lock unlock];
}

//====================================================================
// GSWWebSocketEndpoint

-(BOOL)webSocketShouldAccept:(GSWRequest*)request
{
  /* Accept all connections */
  return YES;
}

-(void)webSocketDidOpen:(GSWWebSocketConnection*)connection
{
  NSString* since;

  /* The framework never sets a user ID - the endpoint does */
  [connection setUserID:
      [NSString stringWithFormat:@"chat-%p", connection]];

  /* Resume: ?since=<seq> replays everything newer than <seq> */
  since=[[connection handshakeRequest] uriElementForKey:@"since"];
  if (since && [since integerValue]>0) {
    [self replaySince:[since integerValue] to:connection];
  }

  /* Greet the client */
  [connection sendText:@"Connected to the GSWeb WebSocket chat demo."];
}

-(void)webSocket:(GSWWebSocketConnection*)connection
   didReceiveText:(NSString*)text
{
  /* Echo back to the sender and broadcast to everyone else */
  [connection sendText:text];
  [self recordAndBroadcast:text from:connection];
}

-(void)webSocket:(GSWWebSocketConnection*)connection
    didReceiveData:(NSData*)data
{
  /* Binary messages are not used in this demo. */
}

-(void)webSocket:(GSWWebSocketConnection*)connection
    didReceivePing:(NSData*)payload
{
  /* Pings are auto-ponged by the manager; this is notification only. */
}

-(void)webSocketDidClose:(GSWWebSocketConnection*)connection
{
  NSDebugMLLog(@"websocket", @"chat connection %@ closed",
               [connection connectionID]);
}

-(void)webSocket:(GSWWebSocketConnection*)connection
      closeCode:(int)code
         reason:(NSString*)reason
{
  NSDebugMLLog(@"websocket", @"chat connection %@ closed (code=%d reason=%@)",
               [connection connectionID], code, reason);
}

@end
