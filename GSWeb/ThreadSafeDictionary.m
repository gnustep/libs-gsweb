/** ThreadSafeDictionary.m - <title>GSWeb: Class ThreadSafeDictionary</title>

   Copyright (C) 2026 Free Software Foundation, Inc.

   Written by:	David Wetzel <dave@turbocat.de>
   Date: 	Dec 2026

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

#import "ThreadSafeDictionary.h"

@implementation ThreadSafeDictionary

- (id)init
{
  if ((self = [super init]) != nil)
    {
      if (pthread_rwlock_init(&_lock, NULL) != 0)
        {
          [self release];
          return nil;
        }
      _lockReady = YES;
      _dict = [NSMutableDictionary new];
    }
  return self;
}

- (void)dealloc
{
  RELEASE(_dict);
  if (_lockReady)
    pthread_rwlock_destroy(&_lock);
  DEALLOC
}

- (id)objectForKey:(id)key
{
  id result = nil;
  pthread_rwlock_rdlock(&_lock);
  @try
    {
      result = [[_dict objectForKey:key] retain];
    }
  @finally
    {
      pthread_rwlock_unlock(&_lock);
    }
  return AUTORELEASE(result);
}

- (NSUInteger)count
{
  NSUInteger n = 0;
  pthread_rwlock_rdlock(&_lock);
  @try
    {
      n = [_dict count];
    }
  @finally
    {
      pthread_rwlock_unlock(&_lock);
    }
  return n;
}

- (NSDictionary *)snapshot
{
  NSDictionary *copy = nil;
  pthread_rwlock_rdlock(&_lock);
  @try
    {
      copy = [_dict copy];
    }
  @finally
    {
      pthread_rwlock_unlock(&_lock);
    }
  return AUTORELEASE(copy);
}

- (NSArray *)allKeys
{
  NSArray *keys = nil;
  pthread_rwlock_rdlock(&_lock);
  @try
    {
      keys = [_dict allKeys];
    }
  @finally
    {
      pthread_rwlock_unlock(&_lock);
    }
  return keys;
}

- (void)setObject:(id)object forKey:(id)key
{
  id old = nil;
  pthread_rwlock_wrlock(&_lock);
  @try
    {
      old = [[_dict objectForKey:key] retain];
      [_dict setObject:object forKey:key];
    }
  @finally
    {
      pthread_rwlock_unlock(&_lock);
      RELEASE(old); /* outside the lock: -dealloc may call back in */
    }
}

- (id)objectForKey:(id)key settingIfAbsent:(id)object
{
  id result = nil;
  pthread_rwlock_wrlock(&_lock);
  @try
    {
      result = [_dict objectForKey:key];
      if (result == nil)
        {
          [_dict setObject:object forKey:key];
          result = object;
        }
      result = [result retain];
    }
  @finally
    {
      pthread_rwlock_unlock(&_lock);
    }
  return AUTORELEASE(result);
}

- (void)removeObjectForKey:(id)key
{
  id old = nil;
  pthread_rwlock_wrlock(&_lock);
  @try
    {
      old = [[_dict objectForKey:key] retain];
      [_dict removeObjectForKey:key];
    }
  @finally
    {
      pthread_rwlock_unlock(&_lock);
      RELEASE(old);
    }
}

@end