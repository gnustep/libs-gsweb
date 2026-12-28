/** ThreadSafeDictionary.h - <title>GSWeb: Class ThreadSafeDictionary</title>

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

#ifndef _ThreadSafeDictionary_h__
#define _ThreadSafeDictionary_h__

#import <Foundation/Foundation.h>
#include <pthread.h>

@interface ThreadSafeDictionary : NSObject
{
  NSMutableDictionary *_dict;
  pthread_rwlock_t     _lock;
  BOOL                 _lockReady;
}

- (id)objectForKey:(id)key;
- (NSUInteger)count;
- (NSDictionary *)snapshot;
- (NSArray *)allKeys;
- (void)setObject:(id)object forKey:(id)key;
- (id)objectForKey:(id)key settingIfAbsent:(id)object;
- (void)removeObjectForKey:(id)key;

@end

#endif /* _ThreadSafeDictionary_h__ */