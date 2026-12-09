/** GSWWebServerResourcesRequestHandler.m - <title>GSWeb: Class GSWWebServerResourcesRequestHandler</title>

   Copyright (C) 2024 Free Software Foundation, Inc.
   
   Written by:	David Wetzel <dave@turbocat.de>
   Date: 	Dec 2024
   
   $Revision$
   $Date$
   $Id$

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

#include "GSWeb.h"

//====================================================================
@implementation GSWWebServerResourcesRequestHandler

-(void)dealloc
{
    NSLog(@"GSWWebServerResourcesRequestHandler: dealloc");

  DESTROY(_webServerResourcesPath);
  [super dealloc];
}

//--------------------------------------------------------------------
-(NSString*)_webServerResourcesPath
{
  if (!_webServerResourcesPath)
    {
      NSLog(@"GSWWebServerResourcesRequestHandler: searching WebServer path");
        NSString* path = nil;
        NSString* searchPath = @"WebServer";
        
        if (!path) {
            NSString *resourcePath = [[NSBundle  mainBundle] resourcePath];
            
            if (resourcePath) {
                NSString *candidate = [resourcePath stringByAppendingPathComponent:searchPath];
                if ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) {
                    NSLog(@"GSWResourceManager: candidate: '%@'", candidate ? candidate : @"(not found)");
                    path = candidate;
                }
            }
        }

      if (path)
        {
          ASSIGN(_webServerResourcesPath,path);
          NSLog(@"GSWWebServerResourcesRequestHandler: WebServerResourcesPath = %@", _webServerResourcesPath);
        };
    };
  return _webServerResourcesPath;
}

//--------------------------------------------------------------------
-(NSString*)_filepathForUri:(NSString*)uri
{
  NSLog(@"GSWWebServerResourcesRequestHandler: _filepathForUri: uri = %@", uri);

  if ([uri hasPrefix:@"/"]) {
    uri = [uri substringFromIndex:1];
  }

  NSString* resourcesPath = [self _webServerResourcesPath];
  if (!resourcesPath) {
    NSLog(@"GSWWebServerResourcesRequestHandler: resourcesPath is nil");
    return nil;
  }
  
    NSArray* components = [uri pathComponents];
    NSArray* fromSecond = components.count > 1
    ? [components subarrayWithRange:NSMakeRange(1, components.count - 1)]
    : @[];
    NSString* fullPath = [resourcesPath stringByAppendingPathComponent: [fromSecond
                                                                         componentsJoinedByString:@"/"]];
    
    
  // Security check: ensure path doesn't contain ..
  if ([fullPath rangeOfString:@".."].location != NSNotFound) {
    NSLog(@"GSWWebServerResourcesRequestHandler: path traversal detected, rejecting: %@", fullPath);
    return nil;
  }
  
  NSLog(@"GSWWebServerResourcesRequestHandler: returning filepath: %@", fullPath);
  return fullPath;
}

//--------------------------------------------------------------------
-(GSWResponse*)handleRequest:(GSWRequest*)aRequest
{
  NSLog(@"GSWWebServerResourcesRequestHandler: ========== handleRequest START ==========");
  GSWResponse* response = nil;
  NSString* uri = [aRequest uri];
  NSLog(@"GSWWebServerResourcesRequestHandler: uri = %@", uri);
  
  // Get the file path for this URI
  NSString* filePath = [self _filepathForUri:uri];
  NSLog(@"GSWWebServerResourcesRequestHandler: filePath = %@", filePath);

  if (filePath) {
    NSLog(@"GSWWebServerResourcesRequestHandler: file exists, opening for reading");
    NSFileHandle* fileHandle = nil;
    unsigned long resourceLength = 0;
    NSString* contentType = nil;
    
    NS_DURING
      {
        NSDictionary* fileAttributes=[[NSFileManager defaultManager] 
                                        attributesOfItemAtPath:filePath
                                                        error:nil];
        resourceLength=(unsigned long)[fileAttributes fileSize];
        NSLog(@"GSWWebServerResourcesRequestHandler: resourceLength = %lu", resourceLength);
        
        fileHandle=[NSFileHandle fileHandleForReadingAtPath:filePath];
        if (!fileHandle) {
          NSLog(@"GSWWebServerResourcesRequestHandler: ERROR - could not open file handle for: %@", filePath);
        }
        
        // Get content type from resource manager
        GSWResourceManager* rmanager = [[GSWApplication application] resourceManager];
        contentType = [rmanager contentTypeForResourcePath:filePath];
        NSLog(@"GSWWebServerResourcesRequestHandler: contentType = %@", contentType);
      }
    NS_HANDLER
      {
        NSLog(@"GSWWebServerResourcesRequestHandler: ERROR - exception: %@", localException);
        [localException raise];
      }
    NS_ENDHANDLER;
    
    if (fileHandle) {
      NSLog(@"GSWWebServerResourcesRequestHandler: creating response with fileHandle");
      response = [[GSWApplication application] createResponseInContext:nil];
      
      if (resourceLength > 0) {
        [response setContentStreamFileHandle:fileHandle
                                 bufferSize:4096
                                   length:resourceLength];
        NSLog(@"GSWWebServerResourcesRequestHandler: set content stream file handle");
      }
      
      if (contentType) {
        [response setHeader:contentType
                    forKey:GSWHTTPHeader_ContentType];
        NSLog(@"GSWWebServerResourcesRequestHandler: set content type: %@", contentType);
      }
      
      [response setHeader:[NSString stringWithFormat:@"%lu", resourceLength]
                forKey:GSWHTTPHeader_ContentLength];
      NSLog(@"GSWWebServerResourcesRequestHandler: set content length: %lu", resourceLength);
    }
    else {
      NSLog(@"GSWWebServerResourcesRequestHandler: fileHandle is nil, unable to open resource");
    }
  }
  else {
    NSLog(@"GSWWebServerResourcesRequestHandler: filePath is nil, resource not found");
  }

  if (!response) {
    NSLog(@"GSWWebServerResourcesRequestHandler: creating 404 response");
    // File not found - return 404
    response = [[GSWApplication application] createResponseInContext:nil];
    [response setStatus:404];
    [response setHeader:@"0" forKey:GSWHTTPHeader_ContentLength];
  }
  
  NSLog(@"GSWWebServerResourcesRequestHandler: returning response: %@", response);
  NSLog(@"GSWWebServerResourcesRequestHandler: ========== handleRequest END ==========");
  return response;
}

+(id)handler
{
  NSLog(@"GSWWebServerResourcesRequestHandler: +handler called");
  return [[GSWWebServerResourcesRequestHandler new] autorelease];
}

@end
