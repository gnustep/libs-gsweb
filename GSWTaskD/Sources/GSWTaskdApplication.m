/** GSWTaskdApplication.m - <title>GSWTaskD: Class GSWTaskdApplication</title>

   Copyright (C) 2026 Free Software Foundation, Inc.

   Written by:	David Wetzel <dave@turbocat.de>
   Date: 	Dec 2026

   <abstract></abstract>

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
*/

#import "GSWTaskdApplication.h"
#import "GSWLocalMonitor.h"
#import "GSWTaskdWOMPHandler.h"
#import "GSWTaskdRESTHandler.h"
#import "HTTPStatusCodes.h"
#import <Foundation/NSFileHandle.h>
#import <Foundation/NSLock.h>
#import <sys/socket.h>
#import <netinet/in.h>   // provides sockaddr_in6 / IN6_IS_ADDR_V4MAPPED /
                         // IPV6_V6ONLY on Linux directly and on FreeBSD via
                         // its transitive <netinet6/in6.h> include
#import <arpa/inet.h>
#import <ifaddrs.h>

@interface GSWTaskdConnection : NSObject
{
@public
  NSFileHandle  *handle;
  NSMutableData *buffer;
  NSTimer       *timeout;
  long long      contentLength; // -1 = not parsed yet
}
@end

@implementation GSWTaskdConnection
- (void)dealloc
{
  RELEASE(handle);
  RELEASE(buffer);
  if (timeout)
    {
      [timeout invalidate];
      DESTROY(timeout);
    }
  DEALLOC
}
@end

@implementation GSWTaskdApplication

static const int defaultPort = 1085;

/* Maximum total number of bytes accepted for an HTTP request, including
   the request line, headers, terminator, and body. */
static const unsigned long maxRequestSize = 1048576; // 1 MB

- (id)init
{
  self = [super init];
  if (self)
    {
      _selfLock = [[NSLock alloc] init];
      _listeningThreads = [[NSMutableArray alloc] init];
      _siteConfig = [[NSMutableDictionary alloc] init];
      _connections = [[NSMutableDictionary alloc] init];
      _allowedAddresses = [[NSMutableSet alloc] init];
      _isRunning = NO;

      // Create the monitor
      _monitor = [[GSWLocalMonitor alloc] init];

      // Default site configuration path
      ASSIGN(_siteConfigPath, @"~/.GNUstep/GSWebTaskd/siteConfig.plist");
    }
  return self;
}

- (GSWLocalMonitor *)monitor
{
  return _monitor;
}

- (NSString *)monitorHost
{
  return _monitorHost;
}

- (void)setMonitorHost:(NSString *)host
{
  ASSIGN(_monitorHost, host);
}

/* Build the set of source addresses that may connect to this daemon:
   loopback, every address assigned to this machine, and the configured
   WOMonitorHost (resolved to its address if it is a name). Called from
   -start before the server socket is bound. */
- (void)buildAllowedAddresses
{
  [_allowedAddresses removeAllObjects];

  // Loopback, always allowed.
  [_allowedAddresses addObject:@"127.0.0.1"];
  [_allowedAddresses addObject:@"::1"];

  // Every address assigned to a local interface.
  struct ifaddrs *interfaces = NULL;
  if (getifaddrs(&interfaces) == 0)
    {
      struct ifaddrs *ifa;
      for (ifa = interfaces; ifa != NULL; ifa = ifa->ifa_next)
        {
          if (ifa->ifa_addr == NULL)
            {
              continue;
            }

          if (ifa->ifa_addr->sa_family == AF_INET)
            {
              char buf[INET_ADDRSTRLEN];
              struct sockaddr_in *sin =
                (struct sockaddr_in *)(void *)ifa->ifa_addr;
              if (inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf)))
                {
                  [_allowedAddresses
                    addObject:[NSString stringWithUTF8String:buf]];
                }
            }
#ifdef AF_INET6
          else if (ifa->ifa_addr->sa_family == AF_INET6)
            {
              char buf[INET6_ADDRSTRLEN];
              struct sockaddr_in6 *sin6 =
                (struct sockaddr_in6 *)(void *)ifa->ifa_addr;
              if (inet_ntop(AF_INET6, &sin6->sin6_addr, buf, sizeof(buf)))
                {
                  [_allowedAddresses
                    addObject:[NSString stringWithUTF8String:buf]];
                }
            }
#endif
        }
      freeifaddrs(interfaces);
    }
  else
    {
      [self logError:@"getifaddrs failed - only loopback connections "
                     @"will be accepted"];
    }

  // The configured WOMonitorHost, resolved to its address if it is a name.
  if (_monitorHost != nil && [_monitorHost length] > 0)
    {
      NSString *address = _monitorHost;

      // Resolve names via NSHost; numeric addresses pass through unchanged.
      NSHost *host = [NSHost hostWithName:_monitorHost];
      if (host != nil)
        {
          NSString *resolved = [host address];
          if (resolved != nil)
            {
              address = resolved;
            }
        }

      [_allowedAddresses addObject:address];
    }
}

/* Return the numeric peer address of a connection as a string, handling
   IPv4, IPv6, and the IPv4-mapped IPv6 form. Returns nil if the peer
   address cannot be determined.

   We do this with getpeername() rather than NSFileHandle's -socketAddress
   because the latter formats IPv6 addresses with the wrong inet_ntop family
   (it passes an AF_INET family for a 16-byte sockaddr_in6), which corrupts
   every IPv6 peer address. */
- (NSString *)peerAddressOfHandle:(NSFileHandle *)handle
{
  int fd = [handle fileDescriptor];
  if (fd < 0)
    {
      return nil;
    }

  struct sockaddr_storage addr;
  socklen_t len = sizeof(addr);

  if (getpeername(fd, (struct sockaddr *)&addr, &len) != 0)
    {
      return nil;
    }

  char buf[INET6_ADDRSTRLEN];

  if (addr.ss_family == AF_INET)
    {
      struct sockaddr_in *sin = (struct sockaddr_in *)(void *)&addr;
      if (inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf)) == NULL)
        {
          return nil;
        }
      return [NSString stringWithUTF8String:buf];
    }
#ifdef AF_INET6
  else if (addr.ss_family == AF_INET6)
    {
      struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)(void *)&addr;

      /* An IPv4-mapped IPv6 address (::ffff:a.b.c.d) is really an IPv4
         peer; normalise it to its dotted-quad form so it matches the
         IPv4 entries in the allowed set. */
      const struct in6_addr *v6 = &sin6->sin6_addr;
      if (IN6_IS_ADDR_V4MAPPED(v6))
        {
          struct in_addr v4;
          memcpy(&v4.s_addr, &v6->s6_addr[12], 4);
          if (inet_ntop(AF_INET, &v4, buf, sizeof(buf)) == NULL)
            {
              return nil;
            }
          return [NSString stringWithUTF8String:buf];
        }

      if (inet_ntop(AF_INET6, v6, buf, sizeof(buf)) == NULL)
        {
          return nil;
        }
      return [NSString stringWithUTF8String:buf];
    }
#endif

  return nil;
}

/* Check whether a freshly accepted connection may be served. Only
   loopback (127.0.0.1 and ::1, v4 and v6), local machine addresses, and
   the configured WOMonitorHost are allowed. */
- (BOOL)isConnectionAllowedFromHandle:(NSFileHandle *)handle
{
  NSString *peer = [self peerAddressOfHandle:handle];

  if (peer == nil)
    {
      return NO;
    }

  return [_allowedAddresses containsObject:peer];
}

- (void)start
{
  [_selfLock lock];

  if (_isRunning)
    {
      [_selfLock unlock];
      return;
    }

  // Load site configuration
  [self loadSiteConfig:_siteConfigPath];

  // Build the set of source addresses allowed to connect (loopback, local
  // machine addresses, and the configured WOMonitorHost).
  [self buildAllowedAddresses];

  // Create and bind server sockets. Listen on all interfaces for both
  // address families so the daemon works in a mixed IPv4/IPv6 environment:
  //   - IPv4: a nil address binds to INADDR_ANY
  //   - IPv6: "::" binds to IN6ADDR_ANY
  // Access is filtered per connection by peer address.
  NSFileHandle *serverHandle = nil;

  NSFileHandle *v4Handle = [self startListeningOnAddress:nil];
  if (v4Handle != nil)
    {
      _serverFileHandle = v4Handle;
      serverHandle = v4Handle;
    }

#ifdef AF_INET6
  NSFileHandle *v6Handle = [self startListeningOnAddress:@"::"];
  if (v6Handle != nil && serverHandle == nil)
    {
      serverHandle = v6Handle;
    }
#endif

  if (serverHandle == nil)
    {
      [self logError:[NSString stringWithFormat:
                                  @"Could not bind to server socket on port %d",
                                  defaultPort]];
      [_selfLock unlock];
      return;
    }

  // Start statistics polling
  [_monitor startStatisticsPolling];

  _isRunning = YES;
  [_selfLock unlock];

  NSLog(@"GSWeb Task Daemon started on all interfaces (IPv4 and IPv6), "
        @"port %d", defaultPort);
}

/* Create a listening server socket for one address family, register it for
   connection notifications, and start accepting. @param address is nil for
   IPv4 (INADDR_ANY) or @"::" for IPv6 (IN6ADDR_ANY). The IPv6 socket is
   forced to IPv6-only so that, on systems whose IPv6 default is dual-stack,
   it does not also claim IPv4 traffic and conflict with the IPv4 socket on
   the same port. Returns the listening handle, or nil on failure. */
- (NSFileHandle *)startListeningOnAddress:(NSString *)address
{
  NSFileHandle *handle = [NSFileHandle
    fileHandleAsServerAtAddress:address
                        service:[NSString stringWithFormat:@"%d", defaultPort]
                       protocol:@"tcp"];
  if (handle == nil)
    {
      return nil;
    }

#ifdef AF_INET6
  // Force IPv6-only for the IPv6 socket (see above).
  if (address != nil)
    {
      int on = 1;
      setsockopt([handle fileDescriptor], IPPROTO_IPV6, IPV6_V6ONLY,
                 &on, sizeof(on));
    }
#endif

  [_listeningThreads addObject:handle];

  [[NSNotificationCenter defaultCenter]
    addObserver:self
       selector:@selector(announceNewConnection:)
           name:NSFileHandleConnectionAcceptedNotification
         object:handle];

  [handle acceptConnectionInBackgroundAndNotify];

  return handle;
}

- (void)announceNewConnection:(NSNotification *)notification
{
  NSFileHandle *listenHandle = [notification object];
  NSFileHandle *inStream = [[notification userInfo]
    objectForKey:NSFileHandleNotificationFileHandleItem];

  [listenHandle acceptConnectionInBackgroundAndNotify];
  if (inStream == nil)
    return;

  // The daemon listens on all interfaces but only serves loopback, local
  // machine addresses, and the configured WOMonitorHost. Drop anything
  // else immediately.
  if (![self isConnectionAllowedFromHandle:inStream])
    {
      NSString *peer = [self peerAddressOfHandle:inStream];
      [self logMessage:@"Rejected connection from %@ (not an allowed "
                       @"source address)",
                       peer == nil ? @"<unknown>" : peer];
      [inStream closeFile];
      return;
    }

  GSWTaskdConnection *conn = [[[GSWTaskdConnection alloc] init] autorelease];
  conn->handle = [inStream retain];
  conn->buffer = [[NSMutableData alloc] init];
  conn->contentLength = -1; // not parsed yet
  conn->timeout =
    [[NSTimer scheduledTimerWithTimeInterval:10.0
                                      target:self
                                    selector:@selector(connectionTimedOut:)
                                    userInfo:conn
                                     repeats:NO] retain];
  [_connections setObject:conn
                   forKey:[NSValue valueWithNonretainedObject:inStream]];

  [[NSNotificationCenter defaultCenter]
    addObserver:self
       selector:@selector(connectionDidRead:)
           name:NSFileHandleReadCompletionNotification
         object:inStream];
  [inStream readInBackgroundAndNotify];
}

- (void)stop
{
  [_selfLock lock];

  _isRunning = NO;

  [_selfLock unlock];
}

- (void)loadSiteConfig:(NSString *)configPath
{
  // Implementation for loading site configuration
  // This would parse plist and configure instance settings
}

- (void)saveSiteConfig:(NSString *)configPath
{
  // Implementation for saving site configuration
  // This would write current settings to plist
}

/* Extract the Content-Length value from a complete header block.
   Returns -1 if the field is absent or malformed. */
- (long long)contentLengthOfHeaders:(NSString *)headerBlock
{
  NSArray   *lines = [headerBlock componentsSeparatedByString:@"\r\n"];
  NSUInteger i;
  for (i = 0; i < [lines count]; i++)
    {
      NSString *line = [lines objectAtIndex:i];
      NSRange   colon = [line rangeOfString:@":"];
      if (colon.location == NSNotFound)
        {
          continue;
        }

      NSString *name = [[line substringToIndex:colon.location]
        stringByTrimmingCharactersInSet:[NSCharacterSet
                                          whitespaceCharacterSet]];
      if ([name caseInsensitiveCompare:@"Content-Length"] != NSOrderedSame)
        {
          continue;
        }

      NSString *value = [[line substringFromIndex:colon.location + 1]
        stringByTrimmingCharactersInSet:[NSCharacterSet
                                          whitespaceCharacterSet]];
      return [value longLongValue];
    }

  return -1;
}

- (void)connectionDidRead:(NSNotification *)note
{
  NSFileHandle *fh = [note object];
  NSData       *chunk =
    [[note userInfo] objectForKey:NSFileHandleNotificationDataItem];
  GSWTaskdConnection *conn =
    [_connections objectForKey:[NSValue valueWithNonretainedObject:fh]];
  if (conn == nil)
    return;

  if ([chunk length] == 0)
    { // peer closed
      [self finishConnection:fh];
      return;
    }

  /* Check the incoming chunk before buffering it. A request larger than
     the configured limit must not be read into memory first. */
  if (([conn->buffer length] + [chunk length]) > maxRequestSize)
    {
      [self sendError:HTTP_REQUEST_ENTITY_TOO_LARGE
              message:@"Request Entity Too Large"
         toConnection:fh];
      [self finishConnection:fh];
      return;
    }

  [conn->buffer appendData:chunk];

  /* Have we received the full header block? */
  NSData *terminator = [@"\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
  NSRange terminatorRange =
    [conn->buffer rangeOfData:terminator
                      options:(NSDataSearchOptions) 0
                        range:NSMakeRange(0, [conn->buffer length])];
  if (terminatorRange.location != NSNotFound)
    {
      /* The header block is complete. Reject an oversized body now,
         before reading it into memory: the body may follow in later
         chunks, and processing the request at this point would never
         see them. */
      if (conn->contentLength < 0)
        {
          NSString *headerBlock = [[[NSString alloc]
            initWithData:[conn->buffer
                           subdataWithRange:NSMakeRange(
                                              0, terminatorRange.location)]
                encoding:NSASCIIStringEncoding] autorelease];
          conn->contentLength = [self contentLengthOfHeaders:headerBlock];
        }

      if (conn->contentLength > (long long) maxRequestSize)
        {
          [self sendError:HTTP_REQUEST_ENTITY_TOO_LARGE
                  message:@"Request Entity Too Large"
             toConnection:fh];
          [self finishConnection:fh];
          return;
        }

      [self processRequestData:conn->buffer onConnection:fh];
      [self finishConnection:fh];
    }
  else
    {
      [fh readInBackgroundAndNotify]; // keep reading
    }
}

- (void)connectionTimedOut:(NSTimer *)timer
{
  GSWTaskdConnection *conn = [timer userInfo];
  if (conn)
    {
      NSString *peer = [self peerAddressOfHandle:conn->handle];
      [self logMessage:@"connection from %@ timed out, closing",
                       peer == nil ? @"<unknown>" : peer];
      [self sendError:HTTP_REQUEST_TIMEOUT
              message:@"Request Timeout"
         toConnection:conn->handle];
      [self finishConnection:conn->handle];
    }
}

- (void)finishConnection:(NSFileHandle *)connection
{
  // Find and remove the connection object for this file handle
  NSValue            *key = [NSValue valueWithNonretainedObject:connection];
  GSWTaskdConnection *conn = [_connections objectForKey:key];

  if (conn)
    {
      /* Invalidate the timeout timer and drop our reference to it. DESTROY
         releases and nils the pointer: the connection object would otherwise
         release the timer again in its -dealloc, and releasing an
         already-freed timer (the run loop frees it right after a fired timer
         returns) is a use-after-free that corrupts the heap and crashes the
         next autorelease pool drain. */
      [conn->timeout invalidate];
      DESTROY(conn->timeout);
      [_connections removeObjectForKey:key];
      [[NSNotificationCenter defaultCenter]
        removeObserver:self
                  name:NSFileHandleReadCompletionNotification
                object:connection];
      [connection closeFile];
    }
}

- (void)processRequestData:(NSData *)requestData
              onConnection:(NSFileHandle *)connection
{
  // Parse the request
  NSString *requestString =
    [[[NSString alloc] initWithData:requestData
                           encoding:NSASCIIStringEncoding] autorelease];
  NSLog(@"GSWTaskD: -processRequestData: from %@: %@",
        [self peerAddressOfHandle:connection] ?: @"<unknown>", requestString);
  NSArray *lines = [requestString componentsSeparatedByString:@"\r\n"];
  if ([lines count] > 0)
    {
      NSString *requestLine = [lines objectAtIndex:0];
      NSLog(@"GSWTaskD: -processRequestData: request line: %@", requestLine);
      NSArray *components = [requestLine componentsSeparatedByString:@" "];
      if ([components count] >= 2)
        {
          NSString *method = [components objectAtIndex:0];
          NSString *path = [components objectAtIndex:1];
          NSLog(@"GSWTaskD: -processRequestData: method: %@", method);
          NSLog(@"GSWTaskD: -processRequestData: path: %@", path);

          // Check if this is a REST API request or WOMP protocol request
          if ([path hasPrefix:@"/list"] || [path hasPrefix:@"/details/"] ||
              [path hasPrefix:@"/launch/"] || [path hasPrefix:@"/terminate/"] ||
              [path hasPrefix:@"/restart/"] || [path hasPrefix:@"/kill/"] ||
              [path hasPrefix:@"/refuse/"] || [path hasPrefix:@"/accept/"])
            {
              GSWTaskdRESTHandler *restHandler = [[[GSWTaskdRESTHandler alloc]
                initWithConnection:connection
                           monitor:_monitor] autorelease];
              [restHandler handleRESTRequest:path];
            }
          else
            {
              GSWTaskdWOMPHandler *wompHandler = [[[GSWTaskdWOMPHandler alloc]
                initWithConnection:connection
                           monitor:_monitor] autorelease];
              [wompHandler handleWOMPRequest:path];
            }
        }
      else
        {
          [self sendError:HTTP_BAD_REQUEST
                  message:@"Bad Request"
             toConnection:connection];
        }
    }
  else
    {
      [self sendError:HTTP_BAD_REQUEST
              message:@"Bad Request"
         toConnection:connection];
    }
}

- (void)sendError:(int)statusCode
          message:(NSString *)message
     toConnection:(NSFileHandle *)connection
{
  NSString *statusMessage;
  switch (statusCode)
    {
    case HTTP_REQUEST_TIMEOUT:
      statusMessage = @"Request Timeout";
      break;
    case HTTP_REQUEST_ENTITY_TOO_LARGE:
      statusMessage = @"Request Entity Too Large";
      break;
    default:
      statusMessage = @"Internal Server Error";
      break;
    }

  NSString *response = [NSString
    stringWithFormat:@"HTTP/1.1 %d %@\r\n", statusCode, statusMessage];
  response = [response stringByAppendingFormat:@"Content-Type: text/plain\r\n"];
  response =
    [response stringByAppendingFormat:@"Content-Length: %lu\r\n",
                                      (unsigned long) [message length]];
  response = [response stringByAppendingFormat:@"Connection: close\r\n"];
  response = [response stringByAppendingFormat:@"\r\n"];
  response = [response stringByAppendingFormat:@"%@", message];

  NSData *responseData = [response dataUsingEncoding:NSASCIIStringEncoding];
  [connection writeData:responseData];
}

- (void)logError:(NSString *)error
{
  NSLog(@"ERROR: %@", error);
}

- (void)logMessage:(NSString *)format, ...
{
  va_list args;
  va_start(args, format);
  NSString *message = [[NSString alloc] initWithFormat:format
                                                locale:nil
                                             arguments:args];
  va_end(args);

  NSLog(@"GSWTaskD: %@", message);

  [message release];
}

- (void)dealloc
{
  [_selfLock release];
  [_listeningThreads release];
  [_siteConfig release];
  [_siteConfigPath release];
  [_connections release];
  [_monitor release];
  [_monitorHost release];
  [_allowedAddresses release];
  DEALLOC
}

@end