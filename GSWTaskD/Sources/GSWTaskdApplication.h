/** GSWTaskdApplication.h - <title>GSWTaskD: Class GSWTaskdApplication</title>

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

#import <Foundation/Foundation.h>

@class GSWLocalMonitor;

/**
 * GSWTaskdApplication is the main daemon class that manages GSWeb instances.
 * It provides HTTP server and instance management functionality.
 */
@interface GSWTaskdApplication : NSObject
{
  NSFileHandle   *_serverFileHandle;
  NSMutableArray *_listeningThreads;
  NSLock         *_selfLock;

  NSString            *_siteConfigPath;
  NSMutableDictionary *_siteConfig;
  NSMutableDictionary *_connections;

  GSWLocalMonitor *_monitor;

  NSString      *_monitorHost;
  NSMutableSet  *_allowedAddresses;

  BOOL _isRunning;
}

/**
 * Get the local monitor
 */
- (GSWLocalMonitor *)monitor;

/**
 * Get or set the WOMonitorHost. This is the only remote address allowed to
 * connect, besides loopback and the machine's own local addresses. May be a
 * name or an IP (v4/v6); it is resolved when the allowed-address set is
 * built. Set this before -start.
 */
- (NSString *)monitorHost;
- (void)setMonitorHost:(NSString *)host;

/**
 * Initialize the application
 */
- (id)init;

/**
 * Start the daemon
 */
- (void)start;

/**
 * Stop the daemon
 */
- (void)stop;

/**
 * Load the site configuration
 */
- (void)loadSiteConfig:(NSString *)configPath;

/**
 * Save the site configuration
 */
- (void)saveSiteConfig:(NSString *)configPath;

/**
 * Create a listening server socket for one address family and start
 * accepting connections on it. @param address is nil for IPv4 (binds to
 * INADDR_ANY) or @"::" for IPv6 (binds to IN6ADDR_ANY). Returns the
 * listening handle, or nil on failure.
 */
- (NSFileHandle *)startListeningOnAddress:(NSString *)address;

/**
 * Handle connection timeout
 */
- (void)connectionTimedOut:(NSTimer *)timer;

/**
 * Finish connection with cleanup
 */
- (void)finishConnection:(NSFileHandle *)connection;

/**
 * Process request data and generate response
 */
- (void)processRequestData:(NSData *)requestData
              onConnection:(NSFileHandle *)connection;

@end