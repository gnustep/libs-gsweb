/** GSWWebSocketFrameCodec.h - <title>GSWeb: Class GSWWebSocketFrameCodec</title>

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

#ifndef _GSWWebSocketFrameCodec_h__
#define _GSWWebSocketFrameCodec_h__

/*
 * RFC 6455 WebSocket frame opcodes
 */
typedef enum {
  GSWWebSocketOpcode_Continue = 0x0,
  GSWWebSocketOpcode_Text     = 0x1,
  GSWWebSocketOpcode_Binary   = 0x2,
  GSWWebSocketOpcode_Close    = 0x8,
  GSWWebSocketOpcode_Ping     = 0x9,
  GSWWebSocketOpcode_Pong     = 0xA
} GSWWebSocketOpcode;

/*
 * A decoded WebSocket frame
 */
@interface GSWWebSocketFrame : NSObject
{
  GSWWebSocketOpcode _opcode;
  BOOL _fin;
  BOOL _masked;
  NSData* _payload;
}
-(id)initWithOpcode:(GSWWebSocketOpcode)opcode
               fin:(BOOL)fin
            masked:(BOOL)masked
          payload:(NSData*)payload;
-(GSWWebSocketOpcode)opcode;
-(BOOL)fin;
-(BOOL)masked;
-(NSData*)payload;
@end

/*
 * Frame codec: decodes incoming frames from a byte buffer,
 * encodes outgoing frames to a byte buffer.
 *
 * The codec is stateful: it tracks fragmentation state across
 * multiple decode calls. One codec instance per connection.
 */
@interface GSWWebSocketFrameCodec : NSObject
{
  NSMutableData* _buffer;
  NSUInteger _maxMessageSize;
  /* Fragmentation reassembly state */
  GSWWebSocketOpcode _fragmentOpcode;
  NSMutableData* _fragmentBuffer;
  BOOL _inFragment;
}

-(id)initWithMaxMessageSize:(NSUInteger)maxMessageSize;
-(void)setMaxMessageSize:(NSUInteger)size;
-(NSUInteger)maxMessageSize;

/*
 * Feed raw bytes into the codec. Returns an array of decoded
 * GSWWebSocketFrame objects (may be empty). If a message size
 * violation is detected, returns nil and the connection should
 * be closed with code 1009.
 */
-(NSArray*)decodeBytes:(NSData*)data;

/*
 * Encode a complete message as one or more frames.
 * Returns the encoded bytes, or nil on error.
 * Messages over _fragmentThreshold are split into fragments.
 */
-(NSData*)encodeText:(NSString*)text;
-(NSData*)encodeData:(NSData*)data;
-(NSData*)encodePing:(NSData*)payload;
-(NSData*)encodePong:(NSData*)payload;
-(NSData*)encodeCloseWithCode:(int)code reason:(NSString*)reason;

/*
 * Encode a single frame (used internally and for testing).
 */
-(NSData*)encodeFrameWithOpcode:(GSWWebSocketOpcode)opcode
                            fin:(BOOL)fin
                         masked:(BOOL)masked
                        payload:(NSData*)payload;

/*
 * Encode a complete message as one or more frames, fragmenting at the
 * internal threshold when it is too large. The first frame carries
 * `opcode`; continuation frames carry opcode 0x0. Server frames are
 * never masked (RFC 6455). Returns nil on error.
 *
 * encodeText:/encodeData: wrap this; callers outside the codec use it
 * directly for ping/pong/close payloads and for text/binary dispatch.
 */
-(NSData*)_encodeMessageWithOpcode:(GSWWebSocketOpcode)opcode
                              data:(NSData*)data;

/*
 * Reset the codec state (e.g. after a protocol error).
 */
-(void)reset;

@end

/*
 * Handshake helpers (RFC 6455 section 4.2.2)
 */
@interface GSWWebSocketFrameCodec (Handshake)
-(NSString*)_wsAcceptKeyForClientKey:(NSString*)clientKey;
@end

#endif // _GSWWebSocketFrameCodec_h__
