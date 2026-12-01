/** GSWWebSocketFrameCodec.m - <title>GSWeb: Class GSWWebSocketFrameCodec</title>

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

#import "GSWWebSocketFrameCodec.h"
#import "GSWConstants.h"
#import "GSWUtils.h"
#import "NSData+SHA1.h"

#include <string.h>
#include <stdio.h>

/* Maximum frame payload length that fits in the 7-bit field */
#define WS_PAYLOAD_7BIT_MAX  125
/* Extended 16-bit length marker */
#define WS_PAYLOAD_16BIT     126
/* Extended 64-bit length marker */
#define WS_PAYLOAD_64BIT     127

/* Default fragment threshold: 64 KB */
#define WS_FRAGMENT_THRESHOLD 65536

//====================================================================
@implementation GSWWebSocketFrame

-(id)initWithOpcode:(GSWWebSocketOpcode)opcode
               fin:(BOOL)fin
            masked:(BOOL)masked
          payload:(NSData*)payload
{
  if (self=[super init]) {
    _opcode=opcode;
    _fin=fin;
    _masked=masked;
    ASSIGNCOPY(_payload, payload);
  }
  return self;
}

-(void)dealloc
{
  [_payload release];
  [super dealloc];
}

-(GSWWebSocketOpcode)opcode { return _opcode; }
-(BOOL)fin { return _fin; }
-(BOOL)masked { return _masked; }
-(NSData*)payload { return _payload; }

-(NSString*)description
{
  return [NSString stringWithFormat:@"<GSWWebSocketFrame opcode=%d fin=%d masked=%d len=%lu>",
          (int)_opcode, (int)_fin, (int)_masked, (unsigned long)[_payload length]];
}

@end

//====================================================================
@implementation GSWWebSocketFrameCodec

-(id)initWithMaxMessageSize:(NSUInteger)maxMessageSize
{
  if (self=[super init]) {
    ASSIGN(_buffer, [NSMutableData data]);
    _maxMessageSize=maxMessageSize;
    _fragmentOpcode=GSWWebSocketOpcode_Continue;
    ASSIGN(_fragmentBuffer, [NSMutableData data]);
    _inFragment=NO;
  }
  return self;
}

-(void)dealloc
{
  [_buffer release];
  [_fragmentBuffer release];
  [super dealloc];
}

-(void)setMaxMessageSize:(NSUInteger)size
{
  _maxMessageSize=size;
}

-(NSUInteger)maxMessageSize
{
  return _maxMessageSize;
}

-(void)_resetFragment
{
  [_fragmentBuffer setLength:0];
  _inFragment=NO;
  _fragmentOpcode=GSWWebSocketOpcode_Continue;
}

-(void)reset
{
  [_buffer setLength:0];
  [self _resetFragment];
}
/*
 * Read a big-endian integer of the specified byte count from a buffer.
 */
static uint64_t _readBE(const unsigned char* p, NSUInteger len)
{
  uint64_t v=0;
  NSUInteger i;
  for (i=0; i<len; i++)
    v=(v<<8) | p[i];
  return v;
}

/*
 * Write a big-endian integer of the specified byte count into a buffer.
 */
static void _writeBE(unsigned char* p, uint64_t v, NSUInteger len)
{
  NSUInteger i;
  for (i=0; i<len; i++) {
    p[len-1-i]=(unsigned char)(v & 0xff);
    v>>=8;
  }
}

-(NSArray*)decodeBytes:(NSData*)data
{
  NSMutableArray* frames=[NSMutableArray array];
  const unsigned char* src;
  NSUInteger srcLen;
  NSUInteger pos;

  if (!data || [data length]==0)
    return frames;

  /* Append new data to the buffer */
  [_buffer appendData:data];
  src=[_buffer bytes];
  srcLen=[_buffer length];
  pos=0;

  while (pos<srcLen) {
    GSWWebSocketOpcode opcode;
    BOOL fin, masked;
    uint64_t payloadLen;
    NSUInteger headerLen;
    const unsigned char* maskKey;
    NSUInteger i;

    /* Need at least 2 bytes for the header */
    if (srcLen-pos<2)
      break;

    fin=(src[pos]&0x80)!=0;
    opcode=(GSWWebSocketOpcode)(src[pos]&0x0f);
    masked=(src[pos+1]&0x80)!=0;
    payloadLen=src[pos+1]&0x7f;
    headerLen=2;

    /* Extended payload length */
    if (payloadLen==WS_PAYLOAD_16BIT) {
      if (srcLen-pos<4)
        break;
      payloadLen=_readBE(src+pos+2, 2);
      headerLen=4;
    }
    else if (payloadLen==WS_PAYLOAD_64BIT) {
      if (srcLen-pos<10)
        break;
      payloadLen=_readBE(src+pos+2, 8);
      headerLen=10;
    }

    /* Sanity check: payload length must be reasonable */
    if (payloadLen>0x7fffffff) {
      /* Too large - protocol error */
      NSDebugMLLog(@"websocket", @"frame payload length %llu too large",
                    (unsigned long long)payloadLen);
      [self reset];
      return nil;
    }

    /* Validate the declared length before waiting for / buffering it */
    if ((opcode>=0x3) && (opcode<=0x7)) {
      /*
       * Opcodes 0x3-0x7 are reserved for future data frames (RFC 6455
       * section 5.2). They must be treated as a protocol error.
       */
      NSDebugMLLog(@"websocket", @"reserved data opcode 0x%x", (int)opcode);
      [self reset];
      return nil;
    }
    if (opcode>=0x8) {
      /* Control frames: payload <= 125 and must not be fragmented */
      if (payloadLen>125 || !fin) {
        NSDebugMLLog(@"websocket", @"invalid control frame (len=%llu fin=%d)",
                      (unsigned long long)payloadLen, (int)fin);
        [self reset];
        return nil;
      }
    }
    else if (opcode==GSWWebSocketOpcode_Continue) {
      if (!_inFragment
          || payloadLen>_maxMessageSize
          || [_fragmentBuffer length]+(NSUInteger)payloadLen>_maxMessageSize) {
        NSDebugMLLog(@"websocket", @"bad or oversized continuation frame");
        [self reset];
        return nil;
      }
    }
    else if ((opcode>=0xB) && (opcode<=0xF)) {
      /*
       * Opcodes 0xB-0xF are reserved for future control frames
       * (RFC 6455 section 5.2). They must be treated as a protocol error.
       */
      NSDebugMLLog(@"websocket", @"reserved control opcode 0x%x", (int)opcode);
      [self reset];
      return nil;
    }
    else if (payloadLen>_maxMessageSize) {
      NSDebugMLLog(@"websocket", @"message size %llu exceeds max %lu",
                    (unsigned long long)payloadLen,
                    (unsigned long)_maxMessageSize);
      [self reset];
      return nil;
    }

    /* Masking key */
    if (masked) {
      if (srcLen-pos<headerLen+4)
        break;
      maskKey=src+pos+headerLen;
      headerLen+=4;
    }
    else
      maskKey=NULL;

    /* Check we have the full payload */
    if (srcLen-pos<headerLen+payloadLen)
      break;

    /* Unmask the payload if needed */
    {
      NSMutableData* payload=[NSMutableData dataWithLength:payloadLen];
      unsigned char* dst=[payload mutableBytes];
      const unsigned char* srcPayload=src+pos+headerLen;

      if (masked) {
        for (i=0; i<payloadLen; i++)
          dst[i]=srcPayload[i]^maskKey[i%4];
      }
      else if (payloadLen>0)
        memcpy(dst, srcPayload, payloadLen);

      pos+=headerLen+payloadLen;

      /* Process the frame based on opcode */
      if (opcode>=0x8) {
        /* Control frame: ping, pong, close */
        if (payloadLen>125) {
          /* Control frames must not have payload > 125 */
          NSDebugMLLog(@"websocket", @"control frame with payload length %llu > 125",
                        (unsigned long long)payloadLen);
          [self reset];
          return nil;
        }
        [frames addObject:[[[GSWWebSocketFrame alloc]
                           initWithOpcode:opcode fin:fin masked:masked
                           payload:payload] autorelease]];
      }
      else if (opcode==GSWWebSocketOpcode_Continue) {
        if (!_inFragment) {
          /* Unexpected continuation */
          NSDebugMLLog(@"websocket", @"unexpected continuation frame");
          [self reset];
          return nil;
        }
        [_fragmentBuffer appendData:payload];
        if ([_fragmentBuffer length]>_maxMessageSize) {
          NSDebugMLLog(@"websocket", @"reassembled message size %lu exceeds max %lu",
                        (unsigned long)[_fragmentBuffer length],
                        (unsigned long)_maxMessageSize);
          [self reset];
          return nil;
        }
        if (fin) {
          /* Complete message */
          [frames addObject:[[[GSWWebSocketFrame alloc]
                                initWithOpcode:_fragmentOpcode
                                fin:YES
                                masked:NO
                                payload:_fragmentBuffer] autorelease]];
          [self _resetFragment];
        }
      }
      else {
        /* Text or binary */
        if (_inFragment) {
          /* New data frame while in a fragment - protocol error */
          NSDebugMLLog(@"websocket", @"new data frame while in fragment");
          [self reset];
          return nil;
        }
        if (fin) {
          /* Complete single-frame message */
          if (payloadLen>_maxMessageSize) {
            NSDebugMLLog(@"websocket", @"message size %llu exceeds max %lu",
                          (unsigned long long)payloadLen,
                          (unsigned long)_maxMessageSize);
            [self reset];
            return nil;
          }
          [frames addObject:[[[GSWWebSocketFrame alloc]
                             initWithOpcode:opcode fin:YES masked:masked
                             payload:payload] autorelease]];
        }
        else {
          /* Start of a fragmented message */
          _inFragment=YES;
          _fragmentOpcode=opcode;
          [_fragmentBuffer setLength:0];
          [_fragmentBuffer appendData:payload];
          if ([_fragmentBuffer length]>_maxMessageSize) {
            NSDebugMLLog(@"websocket", @"fragment size %lu exceeds max %lu",
                          (unsigned long)[_fragmentBuffer length],
                          (unsigned long)_maxMessageSize);
            [self reset];
            return nil;
          }
        }
      }
    }
  }

  /* Trim the consumed portion of the buffer */
  if (pos>0)
    [_buffer replaceBytesInRange:NSMakeRange(0, pos)
                        withBytes:NULL length:0];

  return frames;
}

/*
 * Encode a single frame.
 */
-(NSData*)encodeFrameWithOpcode:(GSWWebSocketOpcode)opcode
                            fin:(BOOL)fin
                         masked:(BOOL)masked
                        payload:(NSData*)payload
{
  NSUInteger payloadLen;
  NSUInteger headerLen;
  NSMutableData* frame;
  unsigned char* buf;
  NSUInteger i;

  if (!payload)
    payload=[NSData data];
  payloadLen=[payload length];

  /* Determine header length */
  if (payloadLen<=WS_PAYLOAD_7BIT_MAX)
    headerLen=2;
  else if (payloadLen<=0xffff)
    headerLen=4;
  else
    headerLen=10;

  if (masked)
    headerLen+=4;

  frame=[NSMutableData dataWithLength:headerLen+payloadLen];
  buf=[frame mutableBytes];

  /* Byte 0: FIN + opcode */
  buf[0]=(fin?0x80:0) | (opcode&0x0f);

  /* Byte 1: mask bit + payload length */
  buf[1]=(masked?0x80:0);
  if (payloadLen<=WS_PAYLOAD_7BIT_MAX)
    buf[1]|=payloadLen;
  else if (payloadLen<=0xffff) {
    buf[1]|=WS_PAYLOAD_16BIT;
    _writeBE(buf+2, payloadLen, 2);
  }
  else {
    buf[1]|=WS_PAYLOAD_64BIT;
    _writeBE(buf+2, payloadLen, 8);
  }

  /* Masking key (server frames are unmasked, but support it for testing) */
  if (masked) {
    /* The mask key sits right after the fixed header + length field. */
    unsigned char* maskKey=buf+headerLen-4;

    for (i=0; i<4; i++)
      maskKey[i]=arc4random()%256;
  }

  /* Payload */
  {
    NSUInteger payloadOffset=headerLen;
    const unsigned char* src=[payload bytes];
    unsigned char* dst=buf+payloadOffset;

    if (masked) {
      const unsigned char* maskKey=buf+headerLen-4;
      for (i=0; i<payloadLen; i++)
        dst[i]=src[i]^maskKey[i%4];
    }
    else if (payloadLen>0)
      memcpy(dst, src, payloadLen);
  }

  return frame;
}

-(NSData*)encodeText:(NSString*)text
{
  NSData* data;
  if (!text)
    return [self encodeFrameWithOpcode:GSWWebSocketOpcode_Text fin:YES masked:NO payload:nil];
  data=[text dataUsingEncoding:NSUTF8StringEncoding];
  return [self _encodeMessageWithOpcode:GSWWebSocketOpcode_Text data:data];
}

-(NSData*)encodeData:(NSData*)data
{
  return [self _encodeMessageWithOpcode:GSWWebSocketOpcode_Binary data:data];
}

-(NSData*)encodePing:(NSData*)payload
{
  if (!payload)
    payload=[NSData data];
  return [self encodeFrameWithOpcode:GSWWebSocketOpcode_Ping fin:YES masked:NO payload:payload];
}

-(NSData*)encodePong:(NSData*)payload
{
  if (!payload)
    payload=[NSData data];
  return [self encodeFrameWithOpcode:GSWWebSocketOpcode_Pong fin:YES masked:NO payload:payload];
}

-(NSData*)encodeCloseWithCode:(int)code reason:(NSString*)reason
{
  NSMutableData* payload=[NSMutableData data];
  unsigned char codeBytes[2];

  if (code>0) {
    codeBytes[0]=(unsigned char)((code>>8)&0xff);
    codeBytes[1]=(unsigned char)(code&0xff);
    [payload appendBytes:codeBytes length:2];
  }
  if (reason && [reason length]>0) {
    NSData* reasonData=[reason dataUsingEncoding:NSUTF8StringEncoding];
    [payload appendData:reasonData];
  }
  return [self encodeFrameWithOpcode:GSWWebSocketOpcode_Close fin:YES masked:NO payload:payload];
}

/*
 * Encode a complete message, fragmenting if it exceeds the threshold.
 * The first frame carries the real opcode; every later frame is a
 * continuation (opcode 0x0) per RFC 6455. Only the final frame sets FIN.
 */
-(NSData*)_encodeMessageWithOpcode:(GSWWebSocketOpcode)opcode data:(NSData*)data
{
  NSUInteger len;
  NSUInteger offset;
  NSUInteger chunkSize;
  BOOL first=YES;
  NSMutableData* result=[NSMutableData data];

  if (!data)
    data=[NSData data];
  len=[data length];

  if (len<=WS_FRAGMENT_THRESHOLD) {
    /* Single frame */
    NSData* frame=[self encodeFrameWithOpcode:opcode fin:YES masked:NO payload:data];
    [result appendData:frame];
    return result;
  }

  /* Fragmented message */
  offset=0;
  while (offset<len) {
    chunkSize=(len-offset>WS_FRAGMENT_THRESHOLD)?WS_FRAGMENT_THRESHOLD:(len-offset);
    {
      BOOL isLast=(offset+chunkSize>=len);
      GSWWebSocketOpcode frameOpcode=first?opcode:GSWWebSocketOpcode_Continue;
      NSData* chunk=[data subdataWithRange:NSMakeRange(offset, chunkSize)];
      NSData* frame=[self encodeFrameWithOpcode:frameOpcode fin:isLast masked:NO payload:chunk];
      [result appendData:frame];
      offset+=chunkSize;
      first=NO;
    }
  }

  return result;
}

@end

//====================================================================
// GSWWebSocketFrameCodec (Handshake)

@implementation GSWWebSocketFrameCodec (Handshake)

/*
 * Compute the Sec-WebSocket-Accept value from the client's
 * Sec-WebSocket-Key.
 *
 * Per RFC 6455 section 4.2.2:
 *   1. Concatenate the key with the magic GUID
 *      "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
 *   2. SHA-1 hash the result
 *   3. Base64-encode the digest
 */
-(NSString*)_wsAcceptKeyForClientKey:(NSString*)clientKey
{
  NSString* combined;
  NSData* data;
  NSData* hash;
  static NSString* magicGUID = @"258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

  if (!clientKey || [clientKey length]==0)
    return nil;

  combined=[NSString stringWithFormat:@"%@%@", clientKey, magicGUID];
  data=[combined dataUsingEncoding:NSASCIIStringEncoding];
  if (!data)
    return nil;

  /* SHA-1 via portable category */
  hash=[data sha1Digest];
  if (!hash)
    return nil;

  /* Base64 (GSWeb's own NSData(Base64) category) */
  return [hash base64Representation];
}

@end
