/** GSWTaskdRequestHandler.h - <title>GSWTaskD: Class
   GSWTaskdRequestHandler</title>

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
 * GSWTaskdRequestHandler is the base class for protocol handlers.
 * It provides shared HTTP response generation and request parsing
 * functionality.
 */
@interface GSWTaskdRequestHandler : NSObject
{
  NSFileHandle        *_connection;
  NSMutableDictionary *_params;
  GSWLocalMonitor     *_monitor;
}

/**
 * Initialize the request handler with connection and monitor.
 */
- (instancetype)initWithConnection:(NSFileHandle *)connection
                           monitor:(GSWLocalMonitor *)monitor;

/**
 * Process the incoming request.
 */
- (void)processRequest;

/**
 * Send HTTP response with status code and message.
 */
- (void)sendResponse:(NSString *)body;

/**
 * Send HTTP response with specific status code.
 */
- (void)sendResponse:(NSString *)body withStatusCode:(int)statusCode;

/**
 * Send HTTP error response.
 */
- (void)sendError:(int)statusCode message:(NSString *)message;

/**
 * Generate HTTP response string.
 */
- (NSString *)generateHTTPResponse:(int)statusCode message:(NSString *)message;

/**
 * Generate error response string.
 */
- (NSString *)generateErrorResponse:(NSString *)errorMessage;

/**
 * Parse query string parameters.
 */
- (void)parseQueryString:(NSString *)query;

/**
 * Parse path components.
 */
- (void)parsePathComponents:(NSString *)path;

/**
 * Log error message.
 */
- (void)logError:(NSString *)error;

/**
 * Log informational message.
 */
- (void)logMessage:(NSString *)message;

@end