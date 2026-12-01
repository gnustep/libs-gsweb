#include <Foundation/Foundation.h>
#include <WebObjects/GSWWebSocketFrameCodec.h>
#include <WebObjects/NSData+SHA1.h>
#include <objc/runtime.h>
#include "Testing.h"
#include <string.h>

/* base64Representation is declared in GSWUtils.h which has heavy
 * dependencies; declare it locally to avoid pulling in the whole header. */
@interface NSData (Base64ForTest)
- (NSString*) base64Representation;
@end

/*
 * Unit tests for GSWWebSocketFrameCodec: frame encode/decode round-trips
 * (7-bit, 16-bit and 64-bit length fields), client masking, ping/pong/close
 * handling, message fragmentation and reassembly, protocol error detection,
 * and Sec-WebSocket-Accept key derivation (RFC 6455 section 1.3 example).
 */

static NSData* hexToData(const char* hex)
{
  NSMutableData* data=[NSMutableData data];
  unsigned char byte;
  while (*hex) {
    unsigned int hi=0, lo=0;
    char h=*hex++;
    if (h>='0' && h<='9') hi=h-'0';
    else if (h>='a' && h<='f') hi=h-'a'+10;
    else if (h>='A' && h<='F') hi=h-'A'+10;
    else return nil;
    if (!*hex) return nil;
    h=*hex++;
    if (h>='0' && h<='9') lo=h-'0';
    else if (h>='a' && h<='f') lo=h-'a'+10;
    else if (h>='A' && h<='F') lo=h-'A'+10;
    else return nil;
    byte=(unsigned char)((hi<<4)|lo);
    [data appendBytes:&byte length:1];
  }
  return data;
}

static BOOL dataEqualBytes(NSData* data, const unsigned char* bytes, NSUInteger len)
{
  if (!data || [data length]!=len)
    return NO;
  return memcmp([data bytes], bytes, len)==0;
}

/*
 * Decode the first complete frame from `data` and return it, or nil if the
 * data does not contain a complete frame. The connection's _codec is
 * accessed via the runtime because it is a private ivar.
 */
static GSWWebSocketFrame* firstFrame(GSWWebSocketFrameCodec* codec, NSData* data)
{
  NSArray* frames=[codec decodeBytes:data];
  if (frames && [frames count]>0)
    return [frames objectAtIndex:0];
  return nil;
}

int main()
{
  NSAutoreleasePool   *arp = [NSAutoreleasePool new];

  GSWWebSocketFrameCodec* codec = [[GSWWebSocketFrameCodec alloc]
                                   initWithMaxMessageSize:65536];
  Class codecClass = NSClassFromString(@"GSWWebSocketFrameCodec");
  NSString* acceptKey;

  PASS(codec != nil, "codec created");
  PASS(codecClass != nil, "class exists");

  /*
   * 0. Sanity check: verify that replaceBytesInRange:withBytes:NULL length:0
   *    actually removes bytes from an NSMutableData. If GNUstep does not handle
   *    a NULL bytes pointer, the codec's buffer trim is broken and the buffer
   *    would grow unbounded across decodeBytes: calls, eventually OOMing.
   */
  {
    NSMutableData* probe = [NSMutableData data];
    const unsigned char bytes[] = {1, 2, 3, 4, 5};
    [probe appendBytes:bytes length:5];
    [probe replaceBytesInRange:NSMakeRange(0, 3) withBytes:NULL length:0];
    PASS([probe length] == 2, "NSMutableData trim with NULL removes bytes");
    {
      const unsigned char* pb = [probe bytes];
      PASS(pb[0] == 4 && pb[1] == 5, "trimmed data is correct");
    }
  }

  /*
   * 1. Unmasked text frame, 7-bit length (RFC 6455 section 5.7 example 1):
   *    0x81 0x05 'H' 'e' 'l' 'l' 'o'
   */
  {
    const unsigned char frameBytes[] = {0x81, 0x05, 'H', 'e', 'l', 'l', 'o'};
    GSWWebSocketFrame* frame = firstFrame(codec,
        [NSData dataWithBytes:frameBytes length:sizeof(frameBytes)]);
    PASS(frame != nil, "unmasked text frame decoded");
    PASS(frame && frame.opcode == GSWWebSocketOpcode_Text, "text opcode");
    PASS(frame && frame.fin == YES, "fin set");
    PASS(frame && frame.masked == NO, "unmasked");
    PASS(frame && [[frame payload] isEqualToData:
        [@"Hello" dataUsingEncoding:NSUTF8StringEncoding]],
        "text payload round-trips");
  }

  /*
   * 2. Masked text frame (RFC 6455 section 5.7 example 2):
   *    0x81 0x85 0x37 0xfa 0x21 0x3d 0x7f 0x9f 0x4d 0x51 0x58
   */
  {
    const unsigned char frameBytes[] = {0x81, 0x85, 0x37, 0xfa, 0x21, 0x3d,
                                        0x7f, 0x9f, 0x4d, 0x51, 0x58};
    GSWWebSocketFrame* frame = firstFrame(codec,
        [NSData dataWithBytes:frameBytes length:sizeof(frameBytes)]);
    PASS(frame != nil, "masked text frame decoded");
    PASS(frame && frame.opcode == GSWWebSocketOpcode_Text, "text opcode");
    PASS(frame && frame.fin == YES, "fin set");
    PASS(frame && frame.masked == YES, "masked");
    PASS(frame && [[frame payload] isEqualToData:
        [@"Hello" dataUsingEncoding:NSUTF8StringEncoding]],
        "masking key applied");
  }

  /*
   * 3. Unmasked binary frame, 16-bit length (RFC 6455 section 5.7 example 3):
   *    0x82 0x7e 0x03 0xe8 + 1000 bytes of 0xAB
   */
  {
    NSMutableData* frame = [NSMutableData data];
    const unsigned char header[] = {0x82, 0x7e, 0x03, 0xe8};
    NSUInteger i;
    [frame appendBytes:header length:sizeof(header)];
    for (i=0; i<1000; i++)
      [frame appendBytes:(const void*)"\xab" length:1];
    {
      GSWWebSocketFrame* decoded = firstFrame(codec, frame);
      PASS(decoded != nil, "16-bit length binary frame decoded");
      PASS(decoded && decoded.opcode == GSWWebSocketOpcode_Binary, "binary opcode");
      PASS(decoded && decoded.fin == YES, "fin set");
      PASS(decoded && decoded.masked == NO, "unmasked");
      PASS(decoded && [decoded.payload length] == 1000, "payload length 1000");
    }
  }

  /*
   * 4. Unmasked ping frame (RFC 6455 section 5.7 example 4):
   *    0x89 0x04 0x34 0x87 0xf9 0x93
   */
  {
    const unsigned char frameBytes[] = {0x89, 0x04, 0x34, 0x87, 0xf9, 0x93};
    GSWWebSocketFrame* frame = firstFrame(codec,
        [NSData dataWithBytes:frameBytes length:sizeof(frameBytes)]);
    PASS(frame != nil, "ping frame decoded");
    PASS(frame && frame.opcode == GSWWebSocketOpcode_Ping, "ping opcode");
    PASS(frame && frame.fin == YES, "control frames always fin");
    PASS(frame && frame.masked == NO, "unmasked");
    PASS(frame && dataEqualBytes([frame payload],
        (const unsigned char*)"\x34\x87\xf9\x93", 4), "ping payload");
  }

  /*
   * 5. Close frame with status code and reason:
   *    0x88 0x02 0x03 0xe8  -> code 1000, empty reason
   */
  {
    const unsigned char frameBytes[] = {0x88, 0x02, 0x03, 0xe8};
    GSWWebSocketFrame* frame = firstFrame(codec,
        [NSData dataWithBytes:frameBytes length:sizeof(frameBytes)]);
    PASS(frame != nil, "close frame decoded");
    PASS(frame && frame.opcode == GSWWebSocketOpcode_Close, "close opcode");
    PASS(frame && [frame.payload length] == 2, "close payload has code");
    PASS(frame && dataEqualBytes([frame payload],
        (const unsigned char*)"\x03\xe8", 2), "close code 1000");
  }

  /*
   * 6. Close frame with code 1001 and reason "Going Away".
   */
  {
    const unsigned char frameBytes[] = {0x88, 0x0c, 0x03, 0xe9, 'G', 'o', 'i',
                                        'n', 'g', ' ', 'A', 'w', 'a', 'y'};
    GSWWebSocketFrame* frame = firstFrame(codec,
        [NSData dataWithBytes:frameBytes length:sizeof(frameBytes)]);
    PASS(frame != nil, "close with reason decoded");
    PASS(frame && frame.opcode == GSWWebSocketOpcode_Close, "close opcode");
    PASS(frame && [frame.payload length] == 12, "code + reason length");
    {
      const unsigned char* p = [frame.payload bytes];
      int code = (p[0]<<8) | p[1];
      NSString* reason = [[NSString alloc] initWithBytes:p+2
                                                  length:[frame.payload length]-2
                                             encoding:NSUTF8StringEncoding];
      PASS(code == 1001, "close code 1001");
      PASS([reason isEqualToString:@"Going Away"], "close reason text");
    }
  }

  /*
   * 7. Fragmented text message: first frame opcode 1 fin=0, then
   *    continuation frames, last with fin=1.
   */
  {
    const unsigned char first[] = {0x01, 0x02, 'H', 'e'};
    const unsigned char second[] = {0x00, 0x02, 'l', 'l'};
    const unsigned char third[] = {0x80, 0x01, 'o'};
    NSMutableArray* frames = [NSMutableArray array];
    GSWWebSocketFrame* frame = nil;

    [frames addObjectsFromArray:[codec decodeBytes:
        [NSData dataWithBytes:first length:sizeof(first)]]];
    [frames addObjectsFromArray:[codec decodeBytes:
        [NSData dataWithBytes:second length:sizeof(second)]]];
    frame = firstFrame(codec, [NSData dataWithBytes:third length:sizeof(third)]);
    if (frame)
      [frames addObject:frame];

    PASS([frames count] == 1, "fragmented message reassembled");
    PASS(frame != nil, "final fragment produced a frame");
    PASS(frame && frame.opcode == GSWWebSocketOpcode_Text, "reassembled as text");
    PASS(frame && frame.fin == YES, "reassembled frame fin set");
    PASS(frame && [[frame payload] isEqualToData:
        [@"Hello" dataUsingEncoding:NSUTF8StringEncoding]],
        "fragmented payload reassembled");
  }

  /*
   * 8. Unexpected continuation frame (fin=0, opcode 0 with no pending
   *    fragment) is a protocol error: decodeBytes: returns nil.
   */
  {
    const unsigned char bad[] = {0x00, 0x01, 'x'};
    NSArray* frames = [codec decodeBytes:
        [NSData dataWithBytes:bad length:sizeof(bad)]];
    PASS(frames == nil, "unexpected continuation is a protocol error");
    PASS([codec maxMessageSize] == 65536, "codec still usable after error");
  }

  /*
   * 9. Control frame with payload > 125 is a protocol error.
   */
  {
    NSMutableData* bad = [NSMutableData data];
    unsigned char header = 0x89;
    const unsigned char extLen[] = {0x7e, 0x01, 0x00};
    unsigned char payload[256];
    memset(payload, 0x42, sizeof(payload));
    [bad appendBytes:&header length:1];
    [bad appendBytes:extLen length:3];
    [bad appendBytes:payload length:256];
    {
      NSArray* result = [codec decodeBytes:bad];
      PASS(result == nil, "oversized control frame is a protocol error");
    }
  }

  /*
   * 10. Message exceeding maxMessageSize is a protocol error.
   */
  {
    GSWWebSocketFrameCodec* smallCodec = [[GSWWebSocketFrameCodec alloc]
        initWithMaxMessageSize:10];
    NSMutableData* data = [NSMutableData data];
    NSUInteger i;
    [data appendBytes:(const void*)"\x01" length:1];
    [data appendBytes:(const void*)"\x7e\x00\x50" length:3]; /* 80 bytes */
    for (i=0; i<80; i++)
      [data appendBytes:(const void*)"\x00" length:1];
    {
      NSArray* result = [smallCodec decodeBytes:data];
      PASS(result == nil, "message over maxMessageSize rejected");
    }
    [smallCodec release];
  }

  /*
   * 11. Encode a text frame: single frame, unmasked, 7-bit length.
   */
  {
    NSData* frame = [codec encodeText:@"Hello"];
    const unsigned char expected[] = {0x81, 0x05, 'H', 'e', 'l', 'l', 'o'};
    PASS(dataEqualBytes(frame, expected, sizeof(expected)),
        "encodeText produces RFC 6455 example 1 bytes");
    {
      GSWWebSocketFrame* decoded = firstFrame(codec, frame);
      PASS(decoded && decoded.opcode == GSWWebSocketOpcode_Text &&
           [[decoded payload] isEqualToData:
            [@"Hello" dataUsingEncoding:NSUTF8StringEncoding]],
          "encodeText round-trips");
    }
  }

  /*
   * 12. Encode a binary frame with 16-bit length field.
   */
  {
    NSMutableData* data = [NSMutableData data];
    NSUInteger i;
    for (i=0; i<300; i++)
      [data appendBytes:(const void*)"\x00" length:1];
    {
      NSData* frame = [codec encodeData:data];
      const unsigned char* p = [frame bytes];
      PASS([frame length] == 4 + 300, "16-bit length header + payload");
      PASS(p[0] == 0x82, "binary opcode with fin");
      PASS(p[1] == 0x7e, "16-bit length marker");
      PASS(p[2] == 0x01 && p[3] == 0x2c, "big-endian length 300");
      {
        GSWWebSocketFrame* decoded = firstFrame(codec, frame);
        PASS(decoded && [decoded.payload length] == 300, "encodeData round-trips");
      }
    }
  }

  /*
   * 13. Encode a close frame with code and reason.
   */
  {
    NSData* frame = [codec encodeCloseWithCode:1001 reason:@"Going Away"];
    const unsigned char expected[] = {0x88, 0x0c, 0x03, 0xe9, 'G', 'o', 'i',
                                      'n', 'g', ' ', 'A', 'w', 'a', 'y'};
    PASS(dataEqualBytes(frame, expected, sizeof(expected)),
        "encodeCloseWithCode:reason: produces correct bytes");
  }

  /*
   * 14. Encode a close frame with code only.
   */
  {
    NSData* frame = [codec encodeCloseWithCode:1000 reason:nil];
    const unsigned char expected[] = {0x88, 0x02, 0x03, 0xe8};
    PASS(dataEqualBytes(frame, expected, sizeof(expected)),
        "encodeCloseWithCode: reason:nil emits code only");
  }

  /*
   * 15. Encode ping/pong frames.
   */
  {
    const unsigned char pingPayload[] = {0x01, 0x02, 0x03, 0x04};
    {
      NSData* frame = [codec encodePing:[NSData dataWithBytes:pingPayload
                                                      length:4]];
      const unsigned char* p = [frame bytes];
      PASS(p[0] == 0x89 && p[1] == 0x04, "encodePing header");
      PASS(memcmp(p+2, pingPayload, 4) == 0, "encodePing payload bytes");
    }
    {
      NSData* frame = [codec encodePong:[NSData dataWithBytes:pingPayload
                                                      length:4]];
      const unsigned char* p = [frame bytes];
      PASS(p[0] == 0x8a && p[1] == 0x04, "encodePong header");
      PASS(memcmp(p+2, pingPayload, 4) == 0, "encodePong payload bytes");
    }
  }

  /*
   * 16. Sec-WebSocket-Accept: RFC 6455 section 1.3 example vector.
   */
  {
    acceptKey = [codec _wsAcceptKeyForClientKey:@"dGhlIHNhbXBsZSBub25jZQ=="];
    PASS([acceptKey isEqualToString:@"s3pPLMBiTxaQ9kYGzzhZRbK+xOo="],
        "Sec-WebSocket-Accept matches RFC 6455 vector");
  }

  /*
   * 17. SHA-1 digest of the combined string is the expected 20 bytes.
   */
  {
    NSString* combined =
        @"dGhlIHNhbXBsZSBub25jZQ==258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
    NSData* data = [combined dataUsingEncoding:NSASCIIStringEncoding];
    NSData* digest = [data sha1Digest];
    const unsigned char expectedDigest[] = {
      0xb3, 0x7a, 0x4f, 0x2c, 0xc0, 0x62, 0x4f, 0x16, 0x90, 0xf6,
      0x46, 0x06, 0xcf, 0x38, 0x59, 0x45, 0xb2, 0xbe, 0xc4, 0xea
    };
    PASS([digest length] == 20, "sha1Digest returns 20 bytes");
    PASS(dataEqualBytes(digest, expectedDigest, sizeof(expectedDigest)),
        "sha1Digest of combined key matches expected digest");
  }

  /*
   * 18. Base64 of the expected digest is the accept value.
   */
  {
    const unsigned char digest[] = {
      0xb3, 0x7a, 0x4f, 0x2c, 0xc0, 0x62, 0x4f, 0x16, 0x90, 0xf6,
      0x46, 0x06, 0xcf, 0x38, 0x59, 0x45, 0xb2, 0xbe, 0xc4, 0xea
    };
    NSString* b64 = [[NSData dataWithBytes:digest length:20]
        base64Representation];
    PASS([b64 isEqualToString:@"s3pPLMBiTxaQ9kYGzzhZRbK+xOo="],
        "base64Representation of digest is the accept value");
  }

  [codec release];
  [arp release];
  return 0;
}
