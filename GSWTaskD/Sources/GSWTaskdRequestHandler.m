/** GSWTaskdRequestHandler.m - <title>GSWTaskD: Class GSWTaskdRequestHandler</title>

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

#import "GSWTaskdRequestHandler.h"
#import "GSWLocalMonitor.h"

@implementation GSWTaskdRequestHandler

- (instancetype)initWithConnection:(NSFileHandle *)connection
                            monitor:(GSWLocalMonitor *)monitor
{
    self = [super init];
    if (self) {
        ASSIGN(_connection, connection);
        ASSIGN(_monitor, monitor);
        _params = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)processRequest
{
    // To be overridden by subclasses
}

- (void)sendResponse:(NSString *)body
{
    NSString *response = [self generateHTTPResponse:200 message:body];
    NSData *responseData = [response dataUsingEncoding:NSASCIIStringEncoding];
    [_connection writeData:responseData];
}

- (void)sendError:(int)statusCode message:(NSString *)message
{
    NSString *response = [self generateHTTPResponse:statusCode message:message];
    NSData *responseData = [response dataUsingEncoding:NSASCIIStringEncoding];
    [_connection writeData:responseData];
}

- (NSString *)generateHTTPResponse:(int)statusCode message:(NSString *)message
{
    NSString *response = [NSString stringWithFormat:@"HTTP/1.1 %d\r\n", statusCode];
    response = [response stringByAppendingFormat:@"Content-Type: text/plain\r\n"];
    response = [response stringByAppendingFormat:@"Content-Length: %lu\r\n", (unsigned long)[message length]];
    response = [response stringByAppendingFormat:@"Connection: close\r\n"];
    response = [response stringByAppendingFormat:@"\r\n"];
    response = [response stringByAppendingFormat:@"%@", message];
    
    return response;
}

- (NSString *)generateErrorResponse:(NSString *)errorMessage
{
    return [self generateHTTPResponse:400 message:[NSString stringWithFormat:@"Error: %@\n", errorMessage]];
}

- (void)parseQueryString:(NSString *)query
{
    NSArray *components = [query componentsSeparatedByString:@"&"];
    
    for (NSString *component in components) {
        NSRange equalRange = [component rangeOfString:@"="];
        if (equalRange.location != NSNotFound) {
            NSString *key = [component substringToIndex:equalRange.location];
            NSString *value = [component substringFromIndex:equalRange.location + 1];
            value = [value stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
            [_params setObject:value forKey:key];
        }
    }
}

- (void)parsePathComponents:(NSString *)path
{
    NSArray *components = [path componentsSeparatedByString:@"/"];
    [_params setObject:components forKey:@"pathComponents"];
}

- (void)logError:(NSString *)error
{
    NSLog(@"ERROR: %@", error);
}

- (void)logMessage:(NSString *)format, ...
{
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    
    NSLog(@"GSWTaskD: %@", message);
    
    [message release];
}

- (void)dealloc
{
    RELEASE(_connection);
    RELEASE(_params);
    RELEASE(_monitor);
    [super dealloc];
}

@end