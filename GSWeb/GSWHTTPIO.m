/** GSWHTTPIO.m - GSWeb: Class GSWHTTPIO
 
 Copyright (C) 2007 Free Software Foundation, Inc.
 
 Written by:	David Wetzel <dave@turbocat.de>
 Date: 	12.11.2007
 
 This file is part of the GNUstep Web Library.
 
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
 **/

#include "config.h"
#include "GSWHTTPIO.h"
#include <Foundation/NSString.h>
#include <Foundation/NSFileHandle.h>
#include <Foundation/NSData.h>
#include <GNUstepBase/NSString+GNUstepBase.h>
#include <Foundation/NSError.h>
#include <Foundation/NSException.h>
#include <Foundation/NSDictionary.h>
#include <Foundation/Foundation.h>

#ifdef HAVE_LIBZ
#include "NSData+Compress.h"
#endif

#include "GSWDefines.h"
#include "GSWConstants.h"
#include "GSWUtils.h"
#include "GSWDebug.h"

#include "GSWMessage.h"
#include "GSWResponse.h"
#include "GSWRequest.h"
#include "GSWApplication.h"
#include "GSWPrivate.h"
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>

#define READ_SIZE 2048

static const NSUInteger GSWStreamCompressionMinSize = 150;
static const NSUInteger GSWStreamCompressionMaxSize = 1048576; // 1MB

static NSString *URIResponseString = @" GNUstep Web\r\n";
static NSString *CONTENT_LENGTHCOLON = @"Content-Length: ";
static NSString *GET = @"GET";
static NSString *POST = @"POST";
static NSString *HEAD = @"HEAD";
static NSString *SPACE = @" ";
static NSString *HEADERSEP = @": ";
static NSString *NEWLINE = @"\r\n";
static NSString *NEWLINE2 = @"\r\n";
static NSString *HTTP11 = @"HTTP/1.1";
/* CONNECTION and KEEP_ALIVE are only referenced by the disabled
   keep-alive code in _sendMessage(); kept commented out so
   -Wunused-variable stays clean. */
// static NSString *CONNECTION = @"Connection";
// static NSString *KEEP_ALIVE = @"keep-alive";
static BOOL      _alwaysAppendContentLength = YES;

//static NSString *CLOSE = @"close";

#ifdef GNUSTEP
/* GSFileHandle declares -setNonBlocking: in its *private* header
   (Source/GSFileHandle.h), which is not installed, so we cannot import it.
   The method does exist at runtime (implemented in Source/GSFileHandle.m).
   An informal protocol declaration lets the compiler type-check the call
   instead of defaulting the return to id and warning with
   -Wobjc-method-access. */
@interface NSObject (GSWebGSFileHandleBridge)
- (void) setNonBlocking: (BOOL)flag;
@end
@class GSFileHandle;
#endif

/* Get error information.
 */
@interface	NSError (GSCategories)
+ (NSError*) _last;
@end

@interface NSFileHandle (GSWFileHandleExtensions)
//- (void) setNonBlocking: (BOOL)flag;

- (NSData*) readDataLine;
@end

@implementation NSFileHandle (GSWFileHandleExtensions)

- (NSData*) readDataLine
{
  NSMutableData	*d;
  int		got,pos=0;
  char		buf[READ_SIZE];
  int   fileDescriptor = [self fileDescriptor];
  
  d = [NSMutableData dataWithCapacity: READ_SIZE];
  while (YES) {
    got = recv(fileDescriptor, &buf[pos], 1, 0);
    if (got < 0) {
      if (errno == EINTR) {
        /* A signal interrupted the read before any data was consumed.
           This is not an error; retry the read. */
        continue;
      }
      /* Any other negative return (e.g. EAGAIN from the SO_RCVTIMEO
         timeout, or ECONNABORTED) ends the read. An EAGAIN timeout is
         a normal "no request" condition: the client opened the
         connection but has not sent anything (e.g. a browser
         preconnect, or an idle connection). Return what we have read
         so far (empty if nothing), which the callers treat as "no
         request". */
      break;
    }
    if (got == 0) {
      /* The peer closed the connection (EOF). */
      break;
    }
    /* got > 0: a byte was read into buf[pos]. */
    if (buf[pos] == 0xa) {            // NL ends the line
      break;
    }
    if (buf[pos] != 0xd) {           // CR is a line terminator, not data
      pos++;
    }
    if (pos >= READ_SIZE) {
      break;
    }
  }
  
  if (pos > 0) {
    [d appendBytes: buf length: pos];
  }
  return d;
}


@end


@implementation GSWHTTPIO

/* Apple is accessing this in Application.java in wotaskd example code -- dw */
+ (void) _setAlwaysAppendContentLength:(BOOL) yn
{
  _alwaysAppendContentLength = yn;
}

+ (BOOL) _alwaysAppendContentLength
{
  return _alwaysAppendContentLength;
}

// PRIVATE
void _unpackHeaderLineAddToDict(NSString *line, NSMutableDictionary* headers)
{
  NSArray   * components = [line componentsSeparatedByString:HEADERSEP];
  NSString  * value      = nil;
  NSArray   * newValue   = nil;
  NSString  * key        = nil;
  NSArray   * prevValue  = nil;
  
  if ((components) && ([components count] == 2)) {
    value = [components objectAtIndex:1];
    key = [components objectAtIndex:0];

    key = [[key stringByTrimmingSpaces]lowercaseString];
    
    if ([key isEqualToString:GSWHTTPHeader_AdaptorVersion[GSWNAMES_INDEX]]
        || [key isEqualToString:GSWHTTPHeader_ServerName[GSWNAMES_INDEX]]) {
//      _requestNamingConv=GSWNAMES_INDEX;
      goto keyDone;
    }
    if ([key isEqualToString:GSWHTTPHeader_AdaptorVersion[WONAMES_INDEX]]
        || [key isEqualToString:GSWHTTPHeader_ServerName[WONAMES_INDEX]]) {
//      _requestNamingConv=WONAMES_INDEX;
      goto keyDone;
    }
    
  keyDone:
    
    prevValue=[headers objectForKey:key];
    if (prevValue) {
      newValue=[prevValue arrayByAddingObject:value];
    } else {
      newValue=[NSArray arrayWithObject:value];
    }
    
    [headers setObject: newValue
                forKey: key];
  }
  
}

//PRIVATE

void _appendMessageHeaders(GSWResponse * message,NSMutableString * headers)
{
  NSMutableDictionary * headerDict = [message headers];
  NSArray             * keyArray = nil;
  int                   i = 0;
  
  if (headerDict != nil)
    {
      NSUInteger count = 0;
      if (![headerDict isKindOfClass:[NSMutableDictionary class]])
	headerDict = [[headerDict mutableCopy] autorelease];
    
      [headerDict removeObjectForKey:GSWHTTPHeader_ContentLength];
      keyArray = [headerDict allKeys];
      count = [keyArray count];

      for (; i < count; i++)
	{
	  NSString    * currentKey = [keyArray objectAtIndex:i];
	  NSArray     * currentValueArray = [headerDict objectForKey:currentKey];
	  if ([currentValueArray isKindOfClass:[NSArray class]])
	    {
	      int x = 0;
	      int valueCount = [currentValueArray count];
	      for (; x < valueCount; x++)
		{
		  [headers appendString:currentKey];
		  [headers appendString:HEADERSEP];
		  [headers appendString:[currentValueArray objectAtIndex:x]];
		  [headers appendString:NEWLINE];
		}
	    }
	  else
	    {
	      NSString * myStrValue = (NSString*) currentValueArray;
	      [headers appendString:currentKey];
	      [headers appendString:HEADERSEP];
	      [headers appendString:myStrValue];
	      [headers appendString:NEWLINE];        
	    }
	}      
    }
}

//PRIVATE
void _sendMessage(GSWResponse * message, 
		  NSFileHandle* fh, 
		  NSString * httpVersion, 
		  GSWRequest * request, 
		  NSMutableString * headers)
{
  int  contentLength = 0;
  //BOOL keepAlive = NO;
  BOOL requestIsHead = NO;
  NSData *compressedContent = nil;

  if (message) {
    if ([message _hasStreamedContent]) {
      contentLength = [message _streamedContentLength];
      // Check if we should compress the file
      if ((contentLength >= GSWStreamCompressionMinSize) && 
          (contentLength < GSWStreamCompressionMaxSize)) {
        #ifdef HAVE_LIBZ
        // Check if the message should be compressed for this request
        if ([message _shouldCompressContentForRequest:request]) {
          // Read entire file and compress
          NSMutableData *rawData = [NSMutableData data];
          NSData *chunk;
          BOOL done = NO;
          while (done == NO) {
            NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
            chunk = [message _readNextChunk];
            if (chunk == nil) {
              done = YES;
            } else {
              [rawData appendData:chunk];
            }
            [pool release];
          }
          
          if ([rawData length] > 0) {
            compressedContent = [rawData deflate];
            if (compressedContent) {
              contentLength = [compressedContent length];
            } else {
              // Compression failed, use raw data
              compressedContent = rawData;
              contentLength = [compressedContent length];
            }
          }
        }
        #endif
      }
    } else {
      contentLength = [message _contentLength];
    }
  }
  
  if (request) {
    /* Keep-alive negotiation is disabled. Preserved for reference:
    NSString * connectionValue = [request headerForKey:CONNECTION];
    if (connectionValue) {
      keepAlive = [connectionValue isEqualToString:KEEP_ALIVE];
    }
    */
    requestIsHead = [[request method] isEqualToString:HEAD];
  }
  
  // If we compressed, update headers
  if (compressedContent) {
    [message setHeader:@"gzip" forKey:GSWHTTPHeader_ContentEncoding];
    [message setHeader:GSWIntToNSString(contentLength) 
               forKey:GSWHTTPHeader_ContentLength];
  }
  
  [headers appendString:GSWIntToNSString([message status])];
  [headers appendString:URIResponseString];

  _appendMessageHeaders(message,headers);
  
  if ([httpVersion isEqualToString:HTTP11]) {
    // bug #24006 keep-alive is not implemented.
    // I am uable to reproduce the need for double clicking on links/forms,
    // but for now, we send close. -- dw
    if (YES /*keepAlive == NO*/) {
      [headers appendString:@"Connection: close\r\n"];
    } else {
      [headers appendString:@"Connection: keep-alive\r\n"];
    }
  }
  
  if ((contentLength > 0) || _alwaysAppendContentLength) {
    [headers appendString:CONTENT_LENGTHCOLON];        
    [headers appendString:[NSString stringWithFormat:@"%d\r\n", contentLength]];        
  }
  [headers appendString:NEWLINE2];        

  [fh writeData: [headers dataUsingEncoding:NSISOLatin1StringEncoding
                       allowLossyConversion:YES]];
  
  if (((requestIsHead == NO) && (contentLength > 0)) && 
      ([message status] != 304)) {    
    if (compressedContent) {
      // Write compressed content
      [fh writeData: compressedContent];
    } else if ([message _hasStreamedContent]) {
      // Stream from file handle in chunks
      NSData* chunk;
        BOOL done = NO;
        while (done == NO) {
          NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
          chunk = [message _readNextChunk];
          if (chunk == nil) {
            done = YES;
          } else {
            [fh writeData: chunk];
          }
          [pool release];
        }
    } else {
      [fh writeData: [message content]];    
    }
  }
}


+ (BOOL) sendUpgradeResponseToHandle:(NSFileHandle*) fh
                             request:(GSWRequest*) request
                          acceptKey:(NSString*) acceptKey
                       subprotocol:(NSString*) subprotocol
{
  NSMutableString * bufferStr = [NSMutableString string];
  NSString        * httpVersion = [request httpVersion];
  int              fd = [fh fileDescriptor];
  ssize_t          written = 0;
  ssize_t          total = 0;
  const char      * cstr = nil;
  NSUInteger       len = 0;

  if (!httpVersion)
    httpVersion = HTTP11;

  [bufferStr appendString:httpVersion];
  [bufferStr appendString:SPACE];
  [bufferStr appendString:@"101"];
  [bufferStr appendString:SPACE];
  [bufferStr appendString:@"Switching Protocols"];
  [bufferStr appendString:NEWLINE];
  [bufferStr appendString:@"Upgrade: websocket"];
  [bufferStr appendString:NEWLINE];
  [bufferStr appendString:@"Connection: Upgrade"];
  [bufferStr appendString:NEWLINE];
  if (acceptKey)
    {
      [bufferStr appendString:@"Sec-WebSocket-Accept: "];
      [bufferStr appendString:acceptKey];
      [bufferStr appendString:NEWLINE];
    };
  if (subprotocol)
    {
      [bufferStr appendString:@"Sec-WebSocket-Protocol: "];
      [bufferStr appendString:subprotocol];
      [bufferStr appendString:NEWLINE];
    };
  [bufferStr appendString:NEWLINE];

  cstr = [bufferStr cStringUsingEncoding:NSASCIIStringEncoding];
  if (!cstr)
    {
      NSDebugMLLog(@"httpio", @"Failed to encode 101 response");
      return NO;
    };
  /* Byte count, not character count: write() speaks bytes. Equal for
     ASCII, but do not rely on that. */
  len = strlen(cstr);

  total = 0;
  while (total < (ssize_t)len)
    {
      written = write(fd, cstr + total, len - total);
      if (written < 0)
	{
	  if (errno == EINTR)
	    continue;
	  NSDebugMLLog(@"httpio", @"write() failed: %s",
			strerror(errno));
	  return NO;
	};
      if (written == 0)
	break;
      total += written;
    };
  return (total == (ssize_t)len);
}


//PRIVATE
+ (void) _getConnectionInfoFromHandle:(NSFileHandle*) fh 
                        remoteAddress:(NSString**) rAddress
                           remotePort:(uint16_t*) rPort
{
  *rAddress = nil;
  *rPort = 0;
  
  int                     fileDescriptor = [fh fileDescriptor];
  struct sockaddr_storage sockAddress;
  socklen_t               address_len = sizeof(sockAddress);
  char                    str[INET6_ADDRSTRLEN];

  if (getpeername(fileDescriptor, (struct sockaddr *) &sockAddress, &address_len) == 0) {

    if (sockAddress.ss_family == AF_INET) {
      struct sockaddr_in *sin = (struct sockaddr_in *) &sockAddress;

      inet_ntop(AF_INET, &sin->sin_addr, str, sizeof(str));

      *rAddress = [NSString stringWithUTF8String:str];
      *rPort = ntohs(sin->sin_port);
    }
#ifdef AF_INET6
    else if (sockAddress.ss_family == AF_INET6) {
      struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *) &sockAddress;

      /* An IPv4-mapped IPv6 address (::ffff:a.b.c.d) is really an IPv4
         peer; normalise it to its dotted-quad form so it matches the
         IPv4 interface addresses used by the local-request checks. */
      if (IN6_IS_ADDR_V4MAPPED(&sin6->sin6_addr)) {
        struct in_addr v4;
        memcpy(&v4.s_addr, &sin6->sin6_addr.s6_addr[12], 4);

        inet_ntop(AF_INET, &v4, str, sizeof(str));

        *rAddress = [NSString stringWithUTF8String:str];
        *rPort = ntohs(sin6->sin6_port);
      }
      else {
        inet_ntop(AF_INET6, &sin6->sin6_addr, str, sizeof(str));

        *rAddress = [NSString stringWithUTF8String:str];
        *rPort = ntohs(sin6->sin6_port);
      }
    }
#endif
    else {
      NSLog(@"_getConnectionInfoFromHandle: unknown address family %d",
            (int) sockAddress.ss_family);
    }
  } else {
    NSLog(@"_getConnectionInfoFromHandle: getpeername failed");
  }
}


+ (NSDictionary*) readHeadersFromHandle:(NSFileHandle*) fh
{
  NSData                *currentLineData = nil;
  unsigned int          length = 0;
  NSMutableDictionary   *headers   = [NSMutableDictionary dictionary];
  NSString * tmpString = nil;
  
  NS_DURING {
    while (YES) {
        currentLineData = [fh readDataLine];
        length = [currentLineData length];
        if (length == 0) {
          break;
        }
        tmpString=[[NSString alloc] initWithData: currentLineData
                                        encoding:NSASCIIStringEncoding];
        
        _unpackHeaderLineAddToDict(tmpString,headers);
  
        [tmpString release]; tmpString = nil;      
    }
  } NS_HANDLER {
    NSLog(@"%s -- %@",__PRETTY_FUNCTION__, localException);
    if (tmpString != nil) {
      [tmpString release]; tmpString = nil;
    }
    headers = nil;
  } NS_ENDHANDLER;
  
  return headers;
}

// GET /infotext.html HTTP/1.1
// Host: www.example.net
+ (NSArray*) readRequestLineFromHandle:(NSFileHandle*) fh
{
  NSString * tmpString = nil;
  NSArray  * components = nil;
  NSData   * currentLineData = nil;
  int        length = 0;

  NS_DURING {
    currentLineData = [fh readDataLine];
    length = [currentLineData length];

    if (length > 0) {
      tmpString=[[NSString alloc] initWithData: currentLineData
                                      encoding:NSASCIIStringEncoding];
      
      components = [tmpString componentsSeparatedByString:@" "];
  
      [tmpString release]; tmpString = nil;
    }
  } NS_HANDLER {
    NSLog(@"%s -- %@",__PRETTY_FUNCTION__, localException);
    if (tmpString != nil) {
      [tmpString release]; tmpString = nil;
    }
    components = nil;
  } NS_ENDHANDLER;
  return components;
}

+ (NSData*) readContentFromFromHandle: fh 
                               method: (NSString *) method
                               length: (int) length
{
  NSData* data = nil;
  
  if ((([method isEqualToString:GET]) || ([method isEqualToString:HEAD])) || 
    ([method isEqualToString:POST] == NO || (length <1))) {
    NSLog(@"%s: unsupportet method '%@'", __PRETTY_FUNCTION__, method);
    return nil;
  }

  data = [fh readDataOfLength: length];
    
  return data;
}



+ (GSWRequest*) readRequestFromFromHandle:(NSFileHandle*) fh
{
  NSDictionary  * headers;
  NSArray       * requestArray;
  int             contentLength = 0;
  NSArray       * tmpValue = nil;
  NSString      * method = nil;
  NSData        * contentData = nil;
  GSWRequest    * request = nil;
  uint16_t        rPort = 0;
  NSString      * rAddress = nil;

    #ifdef GNUSTEP
      [(GSFileHandle *)fh setNonBlocking: NO];
    #endif
  
  // get info about who talks to us
  
  [self _getConnectionInfoFromHandle: fh 
                       remoteAddress: &rAddress
                          remotePort: &rPort];
  
  requestArray = [self readRequestLineFromHandle:fh];
  if ((!requestArray) || ([requestArray count] <3)) { 
    return nil; 
  }
  
  headers = [self readHeadersFromHandle:fh];
  if (!headers) { 
    return nil; 
  }

  method = [requestArray objectAtIndex:0];
  

  if ((tmpValue = [headers objectForKey:GSWHTTPHeader_ContentLength]) && ([tmpValue count])) {
    NSString      * tmpString = [tmpValue objectAtIndex:0];
    
    contentLength = [tmpString intValue];
    contentData = [self readContentFromFromHandle: fh 
                                           method: [requestArray objectAtIndex:0] 
                                           length: contentLength];
  }
      
  request = [[[[GSWApplication application]requestClass]
	       alloc] initWithMethod:method
		      uri:[requestArray objectAtIndex:1]
		      httpVersion:[requestArray objectAtIndex:2]
		      headers:headers
		      content:contentData
		      userInfo:nil];

  if (request != nil)
  {
    [request _setOriginatingAddress:rAddress];
    [request _setOriginatingPort:rPort];
//    [request _setAcceptingAddress:xxx];
//    [request _setAcceptingPort:yyy];
  }
  
  
  return [request autorelease];
}

+ (void) sendResponse:(GSWResponse*) response
             toHandle:(NSFileHandle*) fh
              request:(GSWRequest*) request
{
  NSString        * httpVersion = [response httpVersion];
  NSMutableString * bufferStr = [NSMutableString string];

  [bufferStr appendString:httpVersion];
  [bufferStr appendString:SPACE];

  _sendMessage(response, fh, httpVersion, request, bufferStr);
  
}
      

@end
