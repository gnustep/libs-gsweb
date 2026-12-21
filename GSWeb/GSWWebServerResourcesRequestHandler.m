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
#import <Foundation/NSTimeZone.h>

//====================================================================
@interface GSWWebServerResourcesRequestHandler ()
{
    NSDateFormatter* _httpDateFormatter;
}
@end

@implementation GSWWebServerResourcesRequestHandler

-(void)dealloc
{
  RELEASE(_httpDateFormatter);
  DESTROY(_webServerResourcesPath);
  [super dealloc];
}

-(id)init
{
  if ((self = [super init]) != nil) {
      ASSIGN(_httpDateFormatter, [[[NSDateFormatter alloc] init] autorelease]);
      [_httpDateFormatter setDateFormat:@"EEE, dd MMM yyyy HH:mm:ss zzz"];
      NSLocale* enUS = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
      [_httpDateFormatter setLocale:enUS];
      [enUS release];
      [_httpDateFormatter setTimeZone:[NSTimeZone timeZoneWithName:@"GMT"]];
  }
  return self;
}

//--------------------------------------------------------------------
-(NSString*)_webServerResourcesPath
{
  if (!_webServerResourcesPath)
    {
      NSString* path = nil;
      NSString* searchPath = @"WebServer";
      
      if (!path) {
          NSString *resourcePath = [[NSBundle  mainBundle] resourcePath];
          
          if (resourcePath) {
              NSString *candidate = [resourcePath stringByAppendingPathComponent:searchPath];
              if ([[NSFileManager defaultManager] fileExistsAtPath:candidate]) {
                  path = candidate;
              }
          }
      }

    if (path)
      {
        ASSIGN(_webServerResourcesPath,path);
      };
    };
  return _webServerResourcesPath;
}

//--------------------------------------------------------------------
-(NSString*)_filepathForUri:(NSString*)uri
{
  if ([uri hasPrefix:@"/"]) {
    uri = [uri substringFromIndex:1];
  }

  NSString* resourcesPath = [self _webServerResourcesPath];
  if (!resourcesPath) {
    return nil;
  }
  
  NSArray* components = [uri pathComponents];
  NSString* fullPath = nil;
  
  // Check if URI has framework name: wr/<FrameworkName>/...
  if (components.count >= 3 && [components[0] isEqualToString:@"wr"]) {
    NSString* frameworkName = components[1];
    
    // Security check: framework name must be alphanumeric with underscores only
    NSCharacterSet *invalidChars = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    if ([frameworkName rangeOfCharacterFromSet:invalidChars].location != NSNotFound) {
      return nil;
    }
    
    // Search for the framework bundle (same as GSWResourceManager)
    NSEnumerator * bundleEnumer = [[NSBundle allFrameworks] objectEnumerator];
    NSBundle * currentBundle;
    NSBundle * frameworkBundle = nil;
    
    while ((currentBundle = [bundleEnumer nextObject])) {
      NSDictionary * info = [currentBundle infoDictionary];
      NSString * executable = [info objectForKey:@"CFBundleExecutable"];
      NSString * nsExecutable = [info objectForKey:@"NSExecutable"];
      
      if ((executable && [executable isEqualToString:frameworkName]) ||
          (nsExecutable && [nsExecutable isEqualToString:frameworkName])) {
        frameworkBundle = currentBundle;
        break;
      }
    }
    
    if (frameworkBundle) {
      // Get the framework's WebServer directory
      NSString * fwResourcePath = [frameworkBundle resourcePath];
      NSString * fwWebServerPath = [fwResourcePath stringByAppendingPathComponent:@"WebServer"];
      
      // Build the relative path from the remaining components
      NSArray* fileComponents = [components subarrayWithRange:NSMakeRange(2, components.count - 2)];
      NSString* relativePath = [fileComponents componentsJoinedByString:@"/"];
      
      // Security check: no path traversal in relative path
      if ([relativePath rangeOfString:@".."].location != NSNotFound) {
        return nil;
      }
      
      fullPath = [fwWebServerPath stringByAppendingPathComponent:relativePath];
      
      // Security check: ensure final path is still within WebServer directory
      if (![fullPath hasPrefix:fwWebServerPath]) {
        return nil;
      }
    }
  }
  
  // Fall back to app's WebServer directory
  if (!fullPath) {
    NSArray* fromSecond = components.count > 1
    ? [components subarrayWithRange:NSMakeRange(1, components.count - 1)]
    : @[];
    NSString* relativePath = [fromSecond componentsJoinedByString:@"/"];
    
    // Security check: no path traversal
    if ([relativePath rangeOfString:@".."].location != NSNotFound) {
      return nil;
    }
    
    fullPath = [resourcesPath stringByAppendingPathComponent:relativePath];
    
    // Security check: ensure final path is within resourcesPath
    if (![fullPath hasPrefix:resourcesPath]) {
      return nil;
    }
  }
  
  return fullPath;
}

//--------------------------------------------------------------------
-(GSWResponse*)handleRequest:(GSWRequest*)aRequest
{
  GSWResponse* response = nil;
  NSString* uri = [aRequest uri];
  
  // Get the file path for this URI
  NSString* filePath = [self _filepathForUri:uri];

  if (filePath) {
    NSFileHandle* fileHandle = nil;
    unsigned long resourceLength = 0;
    NSString* contentType = nil;
    NSDictionary* fileAttributes = nil;
    
    NS_DURING
      {
        fileAttributes=[[NSFileManager defaultManager] 
                        attributesOfItemAtPath:filePath
                                                        error:nil];
        resourceLength=(unsigned long)[fileAttributes fileSize];
        
        fileHandle=[NSFileHandle fileHandleForReadingAtPath:filePath];
        
        // Get content type from resource manager
        GSWResourceManager* rmanager = [[GSWApplication application] resourceManager];
        contentType = [rmanager contentTypeForResourcePath:filePath];
      }
    NS_HANDLER
      {
        [localException raise];
      }
    NS_ENDHANDLER;
    
    if (fileHandle) {
      // Get the modification date and ETag for conditional request checking
      NSDate* modificationDate = [fileAttributes objectForKey:NSFileModificationDate];
      NSString* etagString = [NSString stringWithFormat:@"\"%lx-%lx\"", 
          (unsigned long)[fileAttributes fileSize],
          (unsigned long)[modificationDate timeIntervalSince1970]];
      
      // Check for conditional request headers
      NSString* ifNoneMatch = [aRequest headerForKey:@"if-none-match"];
      NSString* ifModifiedSince = [aRequest headerForKey:@"if-modified-since"];
      
      BOOL notModified = NO;
      
      // Check If-None-Match (ETag)
      if (ifNoneMatch) {
        if ([ifNoneMatch isEqualToString:etagString]) {
          notModified = YES;
        }
      }
      
      // Check If-Modified-Since
      if (!notModified && ifModifiedSince && modificationDate) {
        NSDate* ifModifiedSinceDate = [_httpDateFormatter dateFromString:ifModifiedSince];
        
        // Return 304 if the file has not been modified since the given date
        // (i.e., ifModifiedSinceDate >= modificationDate)
        if (ifModifiedSinceDate && [ifModifiedSinceDate compare:modificationDate] != NSOrderedAscending) {
          notModified = YES;
        }
      }
      
      // Create the response
      response = [[GSWApplication application] createResponseInContext:nil];
      
      if (notModified) {
        // Return 304 Not Modified
        [response setStatus:304];
        [response setHeader:@"0" forKey:GSWHTTPHeader_ContentLength];
        [response setHeader:etagString forKey:GSWHTTPHeader_ETag];
        [response setHeader:@"public, max-age=3600" forKey:GSWHTTPHeader_CacheControl];
        
        // Add Date header (current time in HTTP format)
        NSString* dateString = [_httpDateFormatter stringFromDate:[NSDate date]];
        [response setHeader:dateString forKey:GSWHTTPHeader_Date];
        
        // Add Last-Modified header (file modification time)
        if (modificationDate) {
          NSString* lastModifiedString = [_httpDateFormatter stringFromDate:modificationDate];
          [response setHeader:lastModifiedString forKey:GSWHTTPHeader_LastModified];
        }
      } else {
        // Return 200 with content
        if (resourceLength > 0) {
          [response setContentStreamFileHandle:fileHandle
                                   bufferSize:4096
                                     length:resourceLength];
        }
        
        if (contentType) {
          [response setHeader:contentType
                      forKey:GSWHTTPHeader_ContentType];
        }
        
        [response setHeader:[NSString stringWithFormat:@"%lu", resourceLength]
                  forKey:GSWHTTPHeader_ContentLength];
        
        // Add Date header (current time in HTTP format)
        NSString* dateString = [_httpDateFormatter stringFromDate:[NSDate date]];
        [response setHeader:dateString forKey:GSWHTTPHeader_Date];
        
        // Add Last-Modified header (file modification time)
        if (modificationDate) {
          NSString* lastModifiedString = [_httpDateFormatter stringFromDate:modificationDate];
          [response setHeader:lastModifiedString forKey:GSWHTTPHeader_LastModified];
        }
        
        // Add ETag header
        [response setHeader:etagString forKey:GSWHTTPHeader_ETag];
        
        // Add Cache-Control header
        [response setHeader:@"public, max-age=3600" forKey:GSWHTTPHeader_CacheControl];
      }
    }
  }

  if (!response) {
    // File not found - return 404
    response = [[GSWApplication application] createResponseInContext:nil];
    [response setStatus:404];
    [response setHeader:@"0" forKey:GSWHTTPHeader_ContentLength];
  }
  
  return response;
}

+(id)handler
{
  return [[GSWWebServerResourcesRequestHandler new] autorelease];
}

@end
