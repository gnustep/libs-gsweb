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

/**
 * GSWTaskdApplication is the main daemon class that manages GSWeb instances.
 * It provides HTTP server and instance management functionality.
 */
@interface GSWTaskdApplication : NSObject
{
    NSFileHandle *_serverFileHandle;
    NSMutableArray *_listeningThreads;
    NSLock *_selfLock;
    
    NSString *_siteConfigPath;
    NSMutableDictionary *_siteConfig;
    NSMutableDictionary *_connections;
    
    // Instance tracking
    NSMutableArray *_runningInstances;
    
    BOOL _isRunning;
}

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
 * Generate HTTP response with status code and message
 */
- (NSString *)generateHTTPResponse:(int)statusCode message:(NSString *)message;

/**
 * Generate error response
 */
- (NSString *)generateErrorResponse:(NSString *)errorMessage;

/**
 * Send HTTP error response
 */
- (void)sendError:(int)statusCode message:(NSString *)message toConnection:(NSFileHandle *)connection;

/**
 * Save the site configuration
 */
- (void)saveSiteConfig:(NSString *)configPath;

/**
 * Load the site configuration
 */
- (void)loadSiteConfig:(NSString *)configPath;

/**
 * Handle WOMP request
 */
- (NSString *)handleWOMPRequest:(NSString *)path;

/**
 * Handle lifebeat request
 */
- (NSString *)handleLifebeatCommand:(NSDictionary *)params;

/**
 * Handle willStop request
 */
- (NSString *)handleWillStopCommand:(NSDictionary *)params;

/**
 * Handle willCrash request
 */
- (NSString *)handleWillCrashCommand:(NSDictionary *)params;

/**
 * Handle hasStarted request
 */
- (NSString *)handleHasStartedCommand:(NSDictionary *)params;

/**
 * Handle REST API request
 */
- (NSString *)handleRESTRequest:(NSString *)path;

/**
 * Handle list command
 */
- (NSString *)handleListCommand:(NSArray *)pathComponents;

/**
 * Handle details command
 */
- (NSString *)handleDetailsCommand:(NSArray *)pathComponents;

/**
 * Handle launch command
 */
- (NSString *)handleLaunchCommand:(NSArray *)pathComponents;

/**
 * Handle terminate command
 */
- (NSString *)handleTerminateCommand:(NSArray *)pathComponents;

/**
 * Handle restart command
 */
- (NSString *)handleRestartCommand:(NSArray *)pathComponents;

/**
 * Handle kill command
 */
- (NSString *)handleKillCommand:(NSArray *)pathComponents;

/**
 * Generate a response to an HTTP request
 */
- (NSData *)generateResponseForRequest:(NSDictionary *)request;

/**
 * Process request data and generate response
 */
- (void)processRequestData:(NSData *)requestData onConnection:(NSFileHandle *)connection;

/**
 * Handle connection timeout
 */
- (void)connectionTimedOut:(NSTimer *)timer;

@end