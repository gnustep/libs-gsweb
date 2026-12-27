/** HostsPage.m - <title>GSWMonitor: Hosts Page Component</title>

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

#import "HostsPage.h"
#import "GSWMonitorConfig.h"
#import "GSWMonitorController.h"

@implementation HostsPage

//--------------------------------------------------------------------
// Accessors for the hosts list

- (NSArray *)hosts
{
  return [[GSWMonitorConfig sharedConfig] hostArray];
}

- (void)setHosts:(NSArray *)value
{
  // The hosts list is managed by the configuration singleton.
  // This setter exists only to satisfy the WORepetition binding.
  ASSIGN(hosts, value);
}

- (NSString *)availabilityForCurrentHost
{
  NSNumber *available = [[[GSWMonitorController sharedController]
    statusForHost:currentHost] objectForKey:@"available"];
  return (available && [available boolValue]) ? @"Yes" : @"No";
}

- (NSNumber *)instanceCountForCurrentHost
{
  NSArray *instances = [[[GSWMonitorController sharedController]
    statusForHost:currentHost] objectForKey:@"instances"];
  if (instances == nil)
    {
      return [NSNumber numberWithUnsignedInteger:0];
    }
  return [NSNumber numberWithUnsignedInteger:[instances count]];
}

//--------------------------------------------------------------------
// Accessors for the new host name

- (NSString *)newHost
{
  return newHost;
}

- (void)setNewHost:(NSString *)value
{
  ASSIGN(newHost, value);
}

//--------------------------------------------------------------------
// Accessors for error and notice messages

- (NSString *)errorMessage
{
  return errorMessage;
}

- (void)setErrorMessage:(NSString *)value
{
  ASSIGN(errorMessage, value);
}

- (NSString *)noticeMessage
{
  return noticeMessage;
}

- (void)setNoticeMessage:(NSString *)value
{
  ASSIGN(noticeMessage, value);
}

- (BOOL)hasError
{
  return (errorMessage != nil && [errorMessage length] > 0);
}

- (BOOL)hasNotice
{
  return (noticeMessage != nil && [noticeMessage length] > 0);
}

//--------------------------------------------------------------------
// Actions

- (id)addHost
{
  WORequest *request = [[self context] request];
  NSString  *host = [request formValueForKey:@"newHost"];
  NSLog(@"addHost  request: '%@'", request);
  NSLog(@"addHost  host: '%@'", host);

  if (host == nil || [host length] == 0)
    {
      [self setErrorMessage:@"Please enter a host name or IP address."];
      return self;
    }

  // Check for duplicates by canonical key
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSString         *newKey = [config canonicalHostKey:host];
  for (NSString *existingKey in [config hostArray])
    {
      if ([[config canonicalHostKey:existingKey] isEqual:newKey])
        {
          [self
            setErrorMessage:
              [NSString
                stringWithFormat:@"\"%@\" is already in the host list.", host]];
          NSLog(@"setErrorMessage '%@'", errorMessage);
          return self;
        }
    }

  NSLog(@"addHost Host is '%@'", host);
  // Add the host to the configuration and save
  NSLog(@"addHost config is '%@'", config);

  [config addHost:host];
  [config saveChanges];

  // Query the new host right away so its data is available immediately,
  // rather than waiting for the next scheduled refresh tick.
  [[GSWMonitorController sharedController] refreshHost:host];

  [self
    setNoticeMessage:[NSString
                       stringWithFormat:@"\"%@\" was added to the host list.",
                                        host]];
  [self setNewHost:@""];
  return self;
}

- (id)removeHost
{
  NSString *host = currentHost;

  if (host == nil || [host length] == 0)
    {
      [self setErrorMessage:@"No host was specified for removal."];
      return self;
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  if ([[config hostArray] containsObject:host])
    {
      [config removeHost:host];
      [config saveChanges];

      // Drop the host's cache entry now that it is no longer monitored.
      [[GSWMonitorController sharedController] forgetHost:host];

      [self
        setNoticeMessage:
          [NSString
            stringWithFormat:@"\"%@\" was removed from the host list.", host]];
    }
  else
    {
      [self
        setErrorMessage:
          [NSString
            stringWithFormat:@"\"%@\" was not found in the host list.", host]];
    }

  return self;
}

//--------------------------------------------------------------------
// Memory management

- (void)dealloc
{
  RELEASE(hosts);
  RELEASE(newHost);
  RELEASE(errorMessage);
  RELEASE(noticeMessage);
  RELEASE(currentHost);
  [super dealloc];
}

@end
