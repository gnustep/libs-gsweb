/** Chat.h - <title>GSWeb Testing: Class Chat</title>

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

#import <WebObjects/WebObjects.h>

@interface Chat : NSObject <GSWWebSocketEndpoint>
{
  /* Ring buffer of the last 100 messages (for replay and broadcast) */
  NSMutableArray* _history;
  NSUInteger _historyCount;
  NSUInteger _historyHead;
  NSLock* _lock;
}

-(void)webSocketDidClose:(GSWWebSocketConnection*)connection;

/*
 * Record a message in the ring buffer and broadcast it to all other
 * connections.
 */
-(void)recordAndBroadcast:(NSString*)text from:(GSWWebSocketConnection*)connection;

/*
 * Replay messages from the given sequence number to the given connection.
 */
-(void)replaySince:(NSUInteger)sequence to:(GSWWebSocketConnection*)connection;

@end
