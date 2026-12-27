/** GSWTaskdConfig.m - <title>GSWTaskD: Class GSWTaskdConfig</title>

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

#import "GSWTaskDConfig.h"

@implementation GSWTaskdConfig

- (id)initWithConfigPath:(NSString *)configPath
{
  self = [super init];
  if (self)
    {
      ASSIGN(_configPath, configPath);
      _applications = [[NSMutableArray alloc] init];
      _lock = [[NSLock alloc] init];
    }
  return self;
}

- (void)dealloc
{
  RELEASE(_configPath);
  RELEASE(_applications);
  RELEASE(_lock);
  DEALLOC
}

- (BOOL)load
{
  [_lock lock];

  BOOL           success = NO;
  NSFileManager *fileManager = [NSFileManager defaultManager];

  if ([fileManager fileExistsAtPath:_configPath])
    {
      NSData *data = [NSData dataWithContentsOfFile:_configPath];
      if (data != nil)
        {
          NSError      *error = nil;
          NSDictionary *config =
            [NSJSONSerialization JSONObjectWithData:data
                                            options:0
                                              error:&error];

          if (config != nil && error == nil)
            {
              ASSIGN(_password, [config objectForKey:@"password"]);

              NSArray *apps = [config objectForKey:@"applications"];
              if (apps != nil && [apps isKindOfClass:[NSArray class]])
                {
                  [_applications setArray:apps];
                  success = YES;
                }
            }
          else
            {
              NSLog(@"GSWTaskdConfig: Error parsing JSON: %@", error);
            }
        }
    }
  else
    {
      NSLog(@"GSWTaskdConfig: Configuration file not found: %@", _configPath);
    }

  [_lock unlock];
  return success;
}

- (NSString *)password
{
  [_lock lock];
  NSString *result = [_password copy];
  [_lock unlock];
  return [result autorelease];
}

- (NSArray *)applications
{
  [_lock lock];
  NSArray *result = [_applications copy];
  [_lock unlock];
  return result;
}

- (NSDictionary *)applicationWithName:(NSString *)appName
{
  [_lock lock];

  NSDictionary *result = nil;
  for (NSDictionary *app in _applications)
    {
      if ([[app objectForKey:@"name"] isEqualToString:appName])
        {
          result = app;
          break;
        }
    }

  [_lock unlock];
  return result;
}

- (NSArray *)instancesForApplication:(NSString *)appName
{
  [_lock lock];

  NSArray *result = nil;
  for (NSDictionary *app in _applications)
    {
      if ([[app objectForKey:@"name"] isEqualToString:appName])
        {
          result = [app objectForKey:@"instances"];
          break;
        }
    }

  [_lock unlock];
  return result;
}

- (NSDictionary *)dictionary
{
  [_lock lock];

  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  if (_password)
    {
      [result setObject:_password forKey:@"password"];
    }
  if (_applications)
    {
      [result setObject:_applications forKey:@"applications"];
    }

  [_lock unlock];
  return result;
}

@end