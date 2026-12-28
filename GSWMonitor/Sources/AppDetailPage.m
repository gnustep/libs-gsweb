/** AppDetailPage.m - <title>GSWMonitor: App Detail Page Component</title>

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

#import "AppDetailPage.h"
#import "GSWMonitorConfig.h"
#import "GSWMonitorController.h"

// Default interval (seconds) between page reloads when auto-refresh is on.
#define GSWMonitorAppDetailDefaultRefreshRate 60.0

@implementation AppDetailPage

//--------------------------------------------------------------------
// Accessors for the current application

- (NSDictionary *)currentApplication
{
  return currentApplication;
}

- (void)setCurrentApplication:(NSDictionary *)value
{
  ASSIGN(currentApplication, value);
}

//--------------------------------------------------------------------
// Instance list (the merged row list)
//
// The row list is built from the CONFIGURED instances of the current
// application (the source of truth in site.json), then each row is overlaid
// with the LIVE state (state, statistics) read from the controller's per-host
// cache. The row set is therefore stable: configured entries persist even when
// an instance is stopped.

- (NSArray *)instances
{
  GSWMonitorConfig     *config = [GSWMonitorConfig sharedConfig];
  GSWMonitorController *controller = [GSWMonitorController sharedController];

  id app =
    [config applicationWithName:[currentApplication objectForKey:@"name"]];
  NSArray *configured = [config instancesForApplication:app];

  NSMutableArray *rows = [NSMutableArray array];

  NSUInteger i;
  for (i = 0; i < [configured count]; i++)
    {
      NSDictionary *instance = [configured objectAtIndex:i];

      if (![instance isKindOfClass:[NSDictionary class]])
        {
          continue;
        }

      NSString *appName = [instance objectForKey:@"appName"];
      NSString *port = [instance objectForKey:@"port"];

      // Look up the live state for this instance. The instance's bind host
      // is not the taskd's REST address (the taskd only listens on
      // localhost), so the controller searches the cache of every taskd
      // and matches on (appName, port).
      NSString     *state = @"not running";
      NSDictionary *statistics = [NSDictionary dictionary];

      NSDictionary *live = [controller liveInstanceForAppName:appName
                                                         port:port];

      if (live != nil)
        {
          state = [live objectForKey:@"state"];
          if (state == nil)
            {
              state = @"not running";
            }
          statistics = [live objectForKey:@"statistics"];
          if (statistics == nil)
            {
              statistics = [NSDictionary dictionary];
            }
        }

      NSMutableDictionary *row = [instance mutableCopy];
      [row setObject:state forKey:@"state"];
      [row setObject:statistics forKey:@"statistics"];

      // The taskd reports whether the instance refuses new sessions (it
      // learns this when it forwards a refuse/accept command to the app).
      // The live value wins over the config flag so the table column
      // reflects what the application actually does.
      id liveRefuse = [live objectForKey:@"refuseNewSessions"];
      if (liveRefuse != nil)
        {
          [row setObject:liveRefuse forKey:@"refuseNewSessions"];
        }

      [rows addObject:row];
    }

  return rows;
}

- (void)setInstances:(NSArray *)value
{
  // The instance list is built from the configuration and the controller
  // cache. This setter exists only to satisfy the WORepetition binding.
  [self willChangeValueForKey:@"instances"];
  ASSIGN(instances, value);
  [self didChangeValueForKey:@"instances"];
}

//--------------------------------------------------------------------
// Current instance (the repetition's item)

- (NSDictionary *)currentInstance
{
  return currentInstance;
}

- (void)setCurrentInstance:(NSDictionary *)value
{
  ASSIGN(currentInstance, value);
}

- (NSString *)currentHost
{
  return currentHost;
}

- (void)setCurrentHost:(NSString *)value
{
  ASSIGN(currentHost, value);
}

//--------------------------------------------------------------------
// Selection
//
// The selection is an array of instance identity keys held in the component
// ivar. GSWeb caches the component per session, so the selection survives
// across requests. The per-row WOCheckBox pushback lands in
// setIsSelectedInstance:, which the framework calls automatically.

- (NSMutableArray *)selectedInstanceKeys
{
  if (selectedInstanceKeys == nil)
    {
      selectedInstanceKeys = [[NSMutableArray alloc] init];
    }
  return selectedInstanceKeys;
}

- (void)setSelectedInstanceKeys:(NSMutableArray *)value
{
  ASSIGN(selectedInstanceKeys, value);
}

- (BOOL)isSelectedInstance
{
  return
    [[self selectedInstanceKeys] containsObject:[self instanceIdentityKey]];
}

- (void)setIsSelectedInstance:(BOOL)value
{
  NSString       *key = [self instanceIdentityKey];
  NSMutableArray *keys = [self selectedInstanceKeys];

  if (value)
    {
      if (![keys containsObject:key])
        {
          [keys addObject:key];
        }
    }
  else
    {
      [keys removeObject:key];
    }
}

//--------------------------------------------------------------------
// Instance identity helpers

- (NSString *)instanceIdentityKey
{
  return [self instanceIdentityKeyFromDictionary:currentInstance];
}

- (NSString *)instanceIdentityKeyFromDictionary:(NSDictionary *)instance
{
  NSString *host = [instance objectForKey:@"host"];
  NSString *appName = [instance objectForKey:@"appName"];
  NSString *port = [instance objectForKey:@"port"];

  if (host == nil || appName == nil || port == nil)
    {
      return @"";
    }

  return [NSString stringWithFormat:@"instance_%@_%@_%@", host, appName, port];
}

//--------------------------------------------------------------------
// Selected instance lookup
//
// The selection is stored as identity keys. To act on the selected instances,
// the group actions need the actual instance dictionaries. This helper returns
// the instance dictionaries whose identity keys are in the selection.

- (NSArray *)selectedInstances
{
  NSMutableArray *result = [NSMutableArray array];
  NSArray        *all = [self instances];
  NSArray        *keys = [self selectedInstanceKeys];

  NSUInteger i;
  for (i = 0; i < [all count]; i++)
    {
      NSDictionary *instance = [all objectAtIndex:i];

      if ([keys
            containsObject:[self instanceIdentityKeyFromDictionary:instance]])
        {
          [result addObject:instance];
        }
    }

  return result;
}

//--------------------------------------------------------------------
// Group selection

- (WOComponent *)selectAllAction
{
  NSMutableArray *keys = [NSMutableArray array];
  NSArray        *instanceList = [self instances];

  NSUInteger i;
  for (i = 0; i < [instanceList count]; i++)
    {
      NSDictionary *instance = [instanceList objectAtIndex:i];
      [keys addObject:[self instanceIdentityKeyFromDictionary:instance]];
    }

  [self setSelectedInstanceKeys:keys];

  return self;
}

- (WOComponent *)selectNoneAction
{
  [self setSelectedInstanceKeys:[NSMutableArray array]];

  return self;
}

- (WOComponent *)selectRunning
{
  NSMutableArray *keys = [NSMutableArray array];
  NSArray        *instanceList = [self instances];

  NSUInteger i;
  for (i = 0; i < [instanceList count]; i++)
    {
      NSDictionary *instance = [instanceList objectAtIndex:i];

      if ([self isRunningInstance:instance])
        {
          [keys addObject:[self instanceIdentityKeyFromDictionary:instance]];
        }
    }

  [self setSelectedInstanceKeys:keys];

  return self;
}

- (WOComponent *)selectNotRunning
{
  NSMutableArray *keys = [NSMutableArray array];
  NSArray        *instanceList = [self instances];

  NSUInteger i;
  for (i = 0; i < [instanceList count]; i++)
    {
      NSDictionary *instance = [instanceList objectAtIndex:i];

      if (![self isRunningInstance:instance])
        {
          [keys addObject:[self instanceIdentityKeyFromDictionary:instance]];
        }
    }

  [self setSelectedInstanceKeys:keys];

  return self;
}

- (WOComponent *)selectInstanceNamesMatchingFilter
{
  NSString       *filter = [self instanceNameFilterValue];
  NSMutableArray *keys = [NSMutableArray array];

  if (filter == nil)
    {
      filter = @"";
    }

  // Case-insensitive, substring match on the instance name.
  NSString *upperFilter = [filter uppercaseString];
  NSArray  *instanceList = [self instances];

  NSUInteger i;
  for (i = 0; i < [instanceList count]; i++)
    {
      NSDictionary *instance = [instanceList objectAtIndex:i];
      NSString     *name = [self instanceNameFromDictionary:instance];

      if (name != nil && [upperFilter length] > 0 &&
          [[name uppercaseString] rangeOfString:upperFilter].location
            != NSNotFound)
        {
          [keys addObject:[self instanceIdentityKeyFromDictionary:instance]];
        }
    }

  [self setSelectedInstanceKeys:keys];

  return self;
}

//--------------------------------------------------------------------
// Instance state helpers

- (NSString *)stateForInstance:(NSDictionary *)instance
{
  NSString *state = [instance objectForKey:@"state"];

  if (state == nil)
    {
      return @"not running";
    }

  // The live state reported by GSWTaskD is lowercase (e.g. "running");
  // normalize it for display and comparison.
  return state;
}

- (BOOL)isRunningInstance:(NSDictionary *)instance
{
  NSString *state = [self stateForInstance:instance];

  return (state != nil &&
          [state caseInsensitiveCompare:@"running"] == NSOrderedSame);
}

//--------------------------------------------------------------------
// Instance name helpers

- (NSString *)instanceNameFromDictionary:(NSDictionary *)instance
{
  return [instance objectForKey:@"appName"];
}

- (NSString *)instanceHostFromDictionary:(NSDictionary *)instance
{
  return [instance objectForKey:@"host"];
}

- (NSString *)instancePortFromDictionary:(NSDictionary *)instance
{
  return [instance objectForKey:@"port"];
}

- (BOOL)instanceIsRunning:(id)instance
{
  return [self isRunningInstance:instance];
}

//--------------------------------------------------------------------
// Accessors for the filter value

- (NSString *)instanceNameFilterValue
{
  return instanceNameFilterValue;
}

- (void)setInstanceNameFilterValue:(NSString *)value
{
  ASSIGN(instanceNameFilterValue, value);
}

- (NSString *)filterErrorMessage
{
  return filterErrorMessage;
}

- (void)setFilterErrorMessage:(NSString *)value
{
  ASSIGN(filterErrorMessage, value);
}

//--------------------------------------------------------------------
// Accessors for the statistics toggle

- (BOOL)showDetailStatistics
{
  return showDetailStatistics;
}

- (void)setShowDetailStatistics:(BOOL)value
{
  showDetailStatistics = value;
}

- (id)showStatisticsClicked
{
  BOOL newMode = !showDetailStatistics;

  [self setShowDetailStatistics:newMode];

  return self;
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
// Per-instance actions

- (id)startInstance
{
  NSString *appName = [currentInstance objectForKey:@"appName"];
  NSString *port = [currentInstance objectForKey:@"port"];
  NSString *host = [currentInstance objectForKey:@"host"];

  if (appName == nil || port == nil || host == nil)
    {
      [self setErrorMessage:@"No instance name was specified."];
      return self;
    }

  BOOL success = [[GSWMonitorController sharedController] startInstance:appName
                                                                   port:port
                                                                 onHost:host];

  if (success)
    {
      [self setNoticeMessage:[NSString stringWithFormat:@"Launched %@ on %@",
                                                        appName, host]];
    }
  else
    {
      [self
        setErrorMessage:[NSString stringWithFormat:@"Could not start %@ on %@",
                                                   appName, host]];
    }

  return self;
}

- (id)stopInstance
{
  NSString *appName = [currentInstance objectForKey:@"appName"];
  NSString *port = [currentInstance objectForKey:@"port"];
  NSString *host = [currentInstance objectForKey:@"host"];

  if (appName == nil || port == nil || host == nil)
    {
      [self setErrorMessage:@"No instance name was specified."];
      return self;
    }

  BOOL success = [[GSWMonitorController sharedController] stopInstance:appName
                                                                  port:port
                                                                onHost:host];

  if (success)
    {
      [self setNoticeMessage:[NSString stringWithFormat:@"Terminated %@ on %@",
                                                        appName, host]];
    }
  else
    {
      [self setErrorMessage:[NSString
                              stringWithFormat:@"Could not terminate %@ on %@",
                                               appName, host]];
    }

  return self;
}

- (id)toggleAutoRecover
{
  NSString *appName = [currentInstance objectForKey:@"appName"];
  NSString *port = [currentInstance objectForKey:@"port"];
  NSString *host = [currentInstance objectForKey:@"host"];

  if (appName == nil || port == nil || host == nil)
    {
      [self setErrorMessage:@"No instance name was specified."];
      return self;
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];

  NSMutableDictionary *instanceDict = [currentInstance mutableCopy];
  BOOL newAutoRecover = ![[instanceDict objectForKey:@"autoRecover"] boolValue];
  [instanceDict setObject:[NSNumber numberWithBool:newAutoRecover]
                   forKey:@"autoRecover"];

  [config updateInstance:instanceDict inApplication:appName];
  [config saveChanges];

  return self;
}

- (id)toggleRefuseNewSessions
{
  NSString *appName = [currentInstance objectForKey:@"appName"];
  NSString *port = [currentInstance objectForKey:@"port"];
  NSString *host = [currentInstance objectForKey:@"host"];

  if (appName == nil || port == nil || host == nil)
    {
      [self setErrorMessage:@"No instance name was specified."];
      return self;
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];

  NSMutableDictionary *instanceDict = [currentInstance mutableCopy];
  BOOL                 newRefuseSessions
    = ![[instanceDict objectForKey:@"refuseNewSessions"] boolValue];
  [instanceDict setObject:[NSNumber numberWithBool:newRefuseSessions]
                   forKey:@"refuseNewSessions"];

  // Tell the host's taskd to apply the new state. The taskd forwards the
  // command to the application's GSWeb admin endpoint.
  if (newRefuseSessions)
    {
      [[GSWMonitorController sharedController]
        refuseNewSessionsForInstance:appName
                                port:port
                              onHost:host];
    }
  else
    {
      [[GSWMonitorController sharedController]
        acceptNewSessionsForInstance:appName
                                port:port
                              onHost:host];
    }

  // Update the cached flag right away so the table column reflects the new
  // state without waiting for the next /list refresh.
  [[GSWMonitorController sharedController]
    updateCachedRefuseNewSessions:newRefuseSessions
                          appName:appName
                             port:port];

  [config updateInstance:instanceDict inApplication:appName];
  [config saveChanges];

  return self;
}

- (id)toggleScheduling
{
  NSString *appName = [currentInstance objectForKey:@"appName"];
  NSString *port = [currentInstance objectForKey:@"port"];
  NSString *host = [currentInstance objectForKey:@"host"];

  if (appName == nil || port == nil || host == nil)
    {
      [self setErrorMessage:@"No instance name was specified."];
      return self;
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];

  NSMutableDictionary *instanceDict = [currentInstance mutableCopy];
  BOOL newScheduling = ![[instanceDict objectForKey:@"scheduling"] boolValue];
  [instanceDict setObject:[NSNumber numberWithBool:newScheduling]
                   forKey:@"scheduling"];

  [config updateInstance:instanceDict inApplication:appName];
  [config saveChanges];

  return self;
}

- (id)deleteInstance
{
  NSString *appName = [currentInstance objectForKey:@"appName"];
  NSString *port = [currentInstance objectForKey:@"port"];
  NSString *host = [currentInstance objectForKey:@"host"];

  if (appName == nil || port == nil || host == nil)
    {
      [self setErrorMessage:@"No instance name was specified."];
      return self;
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  [config removeInstance:currentInstance fromApplication:appName];
  [config saveChanges];

  [self setNoticeMessage:[NSString
                           stringWithFormat:@"Removed instance %@ on %@",
                                            [self instanceIdentityKey], host]];

  return self;
}

- (id)configureInstance
{
  // The configuration page is not yet implemented. This action is a
  // placeholder for future functionality.
  [self setErrorMessage:@"The configuration page is not yet implemented."];
  return self;
}

//--------------------------------------------------------------------
// Group actions
//
// Each group action acts on the instances whose identity keys are in the
// page-level selection.

- (id)startAllClicked
{
  NSArray *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSString *appName = [instance objectForKey:@"appName"];
      NSString *port = [instance objectForKey:@"port"];
      NSString *host = [instance objectForKey:@"host"];

      if (appName != nil && port != nil && host != nil)
        {
          [[GSWMonitorController sharedController] startInstance:appName
                                                            port:port
                                                          onHost:host];
        }
    }

  return self;
}

- (id)stopAllClicked
{
  NSArray *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSString *appName = [instance objectForKey:@"appName"];
      NSString *port = [instance objectForKey:@"port"];
      NSString *host = [instance objectForKey:@"host"];

      if (appName != nil && port != nil && host != nil)
        {
          [[GSWMonitorController sharedController] stopInstance:appName
                                                           port:port
                                                         onHost:host];
        }
    }

  return self;
}

- (id)autoRecoverEnableAllClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSMutableDictionary *instanceDict = [instance mutableCopy];
      [instanceDict setObject:[NSNumber numberWithBool:YES]
                       forKey:@"autoRecover"];

      NSString *appName = [instance objectForKey:@"appName"];
      if (appName != nil)
        {
          [config updateInstance:instanceDict inApplication:appName];
        }
    }

  [config saveChanges];

  return self;
}

- (id)autoRecoverDisableAllClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSMutableDictionary *instanceDict = [instance mutableCopy];
      [instanceDict setObject:[NSNumber numberWithBool:NO]
                       forKey:@"autoRecover"];

      NSString *appName = [instance objectForKey:@"appName"];
      if (appName != nil)
        {
          [config updateInstance:instanceDict inApplication:appName];
        }
    }

  [config saveChanges];

  return self;
}

- (id)acceptNewSessionsAllClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSString *appName = [instance objectForKey:@"appName"];
      NSString *port = [instance objectForKey:@"port"];
      NSString *host = [instance objectForKey:@"host"];

      if (appName == nil || port == nil || host == nil)
        {
          continue;
        }

      // Ask the host's taskd to let the instance take new sessions again.
      // The taskd forwards the command to the application's GSWeb admin
      // endpoint.
      [[GSWMonitorController sharedController]
        acceptNewSessionsForInstance:appName
                                port:port
                              onHost:host];

      // Update the cached flag right away so the table column reflects the
      // new state without waiting for the next /list refresh.
      [[GSWMonitorController sharedController]
        updateCachedRefuseNewSessions:NO
                              appName:appName
                                 port:port];

      // Record the state in the configuration so the table column updates
      // even while the instance is not running.
      NSMutableDictionary *instanceDict = [instance mutableCopy];
      [instanceDict setObject:[NSNumber numberWithBool:NO]
                       forKey:@"refuseNewSessions"];
      [config updateInstance:instanceDict inApplication:appName];
    }

  [config saveChanges];

  return self;
}

- (id)refuseNewSessionsAllClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSString *appName = [instance objectForKey:@"appName"];
      NSString *port = [instance objectForKey:@"port"];
      NSString *host = [instance objectForKey:@"host"];

      if (appName == nil || port == nil || host == nil)
        {
          continue;
        }

      // Ask the host's taskd to make the instance refuse new sessions.
      // The taskd forwards the command to the application's GSWeb admin
      // endpoint.
      [[GSWMonitorController sharedController]
        refuseNewSessionsForInstance:appName
                                port:port
                              onHost:host];

      // Update the cached flag right away so the table column reflects the
      // new state without waiting for the next /list refresh.
      [[GSWMonitorController sharedController]
        updateCachedRefuseNewSessions:YES
                              appName:appName
                                 port:port];

      // Record the state in the configuration so the table column updates
      // even while the instance is not running.
      NSMutableDictionary *instanceDict = [instance mutableCopy];
      [instanceDict setObject:[NSNumber numberWithBool:YES]
                       forKey:@"refuseNewSessions"];
      [config updateInstance:instanceDict inApplication:appName];
    }

  [config saveChanges];

  return self;
}

- (id)schedulingEnableAllClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSMutableDictionary *instanceDict = [instance mutableCopy];
      [instanceDict setObject:[NSNumber numberWithBool:YES]
                       forKey:@"scheduling"];

      NSString *appName = [instance objectForKey:@"appName"];
      if (appName != nil)
        {
          [config updateInstance:instanceDict inApplication:appName];
        }
    }

  [config saveChanges];

  return self;
}

- (id)schedulingDisableAllClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSMutableDictionary *instanceDict = [instance mutableCopy];
      [instanceDict setObject:[NSNumber numberWithBool:NO]
                       forKey:@"scheduling"];

      NSString *appName = [instance objectForKey:@"appName"];
      if (appName != nil)
        {
          [config updateInstance:instanceDict inApplication:appName];
        }
    }

  [config saveChanges];

  return self;
}

- (id)clearAllDeathsClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSMutableDictionary *instanceDict = [instance mutableCopy];
      [instanceDict setObject:[NSNumber numberWithInt:0] forKey:@"deaths"];

      NSString *appName = [instance objectForKey:@"appName"];
      if (appName != nil)
        {
          [config updateInstance:instanceDict inApplication:appName];
        }
    }

  [config saveChanges];

  return self;
}

- (id)deleteAllInstancesClicked
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *selected = [self selectedInstances];

  NSUInteger i;
  for (i = 0; i < [selected count]; i++)
    {
      NSDictionary *instance = [selected objectAtIndex:i];

      NSString *appName = [instance objectForKey:@"appName"];
      if (appName != nil)
        {
          [config removeInstance:instance fromApplication:appName];
        }
    }

  [config saveChanges];

  return self;
}

//--------------------------------------------------------------------
// Add instance

- (NSString *)portToAdd
{
  return portToAdd;
}

- (void)setPortToAdd:(NSString *)value
{
  ASSIGN(portToAdd, value);
}

- (NSString *)selectedHost
{
  return selectedHost;
}

- (void)setSelectedHost:(NSString *)value
{
  ASSIGN(selectedHost, value);
}

- (NSArray *)hostArray
{
  return [[GSWMonitorConfig sharedConfig] hostArray];
}

- (BOOL)hasHosts
{
  return ([[self hostArray] count] > 0);
}

- (id)addInstanceClicked
{
  NSString *appName = [currentApplication objectForKey:@"name"];
  if (appName == nil)
    {
      [self setErrorMessage:@"No application was specified."];
      return self;
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  id                host = [config hostWithName:selectedHost];
  NSInteger         portNumber = [portToAdd integerValue];
  NSString *port = [NSString stringWithFormat:@"%ld", (long) portNumber];

  if (host == nil)
    {
      [self setErrorMessage:@"No host was specified."];
      return self;
    }

  if (portNumber < 1086 || portNumber > 65535)
    {
      [self setErrorMessage:@"Must specify a valid port number (1086-65535)."];
      return self;
    }

  NSArray *instancesWithHost = [config instancesWithHostName:selectedHost];

  NSUInteger i;
  for (i = 0; i < [instancesWithHost count]; i++)
    {
      NSDictionary *instance = [instancesWithHost objectAtIndex:i];

      // Match on appName and port. The port is compared as a number:
      // the config may hold it as a string or (from an older discovery
      // run) as a JSON number.
      id instancePort = [instance objectForKey:@"port"];

      if ([instance isKindOfClass:[NSDictionary class]] &&
          [[instance objectForKey:@"appName"] isEqual:appName]
          && instancePort != nil && [instancePort integerValue] == portNumber)
        {
          [self setErrorMessage:@"The specified instance already exists."];
          return self;
        }
    }

  // Check the live state as well: the app may already be running on this
  // host and port even though it is not in the configuration (e.g. it was
  // discovered via a lifebeat). Match on appName and port; the host is the
  // taskd we are querying.
  GSWMonitorController *controller = [GSWMonitorController sharedController];
  NSArray *liveInstances = [controller availableInstancesForHost:selectedHost];

  NSUInteger j;
  for (j = 0; j < [liveInstances count]; j++)
    {
      NSDictionary *live = [liveInstances objectAtIndex:j];

      if ([live isKindOfClass:[NSDictionary class]] &&
          [[live objectForKey:@"appName"] isEqual:appName])
        {
          id livePort = [live objectForKey:@"port"];
          if (livePort != nil && [livePort integerValue] == portNumber)
            {
              [self setErrorMessage:[NSString
                                      stringWithFormat:
                                        @"The app is already running on %@:%@.",
                                        selectedHost, port]];
              return self;
            }
        }
    }

  // Add the instance to the configuration and save.
  NSMutableDictionary *newInstance = [NSMutableDictionary dictionary];
  [newInstance setObject:host forKey:@"host"];
  [newInstance setObject:appName forKey:@"appName"];
  [newInstance setObject:port forKey:@"port"];
  [newInstance setObject:@"" forKey:@"args"];
  [newInstance setObject:[NSNumber numberWithBool:YES] forKey:@"autoStart"];
  [newInstance setObject:[NSNumber numberWithBool:NO] forKey:@"autoRecover"];
  [newInstance setObject:[NSNumber numberWithBool:NO]
                  forKey:@"refuseNewSessions"];
  [newInstance setObject:[NSNumber numberWithBool:NO] forKey:@"scheduling"];

  [config addInstance:newInstance toApplication:appName];
  [config saveChanges];

  [self setNoticeMessage:[NSString stringWithFormat:@"Added instance %@ on %@",
                                                    port, selectedHost]];
  [self setPortToAdd:@""];

  return self;
}

//--------------------------------------------------------------------
// Display helpers

- (NSString *)instanceDisplayName
{
  NSString *appName = [currentInstance objectForKey:@"appName"];
  return appName;
}

- (NSString *)instanceHostPort
{
  NSString *host = [currentInstance objectForKey:@"host"];
  NSString *port = [currentInstance objectForKey:@"port"];

  if (host == nil || port == nil)
    {
      return @"";
    }

  return [NSString stringWithFormat:@"%@:%@", host, port];
}

- (NSString *)instanceState
{
  return [self stateForInstance:currentInstance];
}

- (NSString *)instanceStatusImage
{
  // The status image reflects the live state of the instance: a green
  // circle when running, a red circle otherwise.
  if ([self isRunningInstance:currentInstance])
    {
      return @"status-running.svg";
    }

  return @"status-stopped.svg";
}

- (NSString *)instanceStatusImageText
{
  // The text description of the instance's status.
  return [self instanceState];
}

- (NSString *)woStatsURL
{
  // Construct the URL to the WOStats direct action for the current instance.
  //
  // The URL is built from the incoming request so it works no matter how the
  // apps are published: the adaptor prefix (e.g. /WebObjects or /wo) is taken
  // from the request's own URL, and the host/port from the request (web server
  // mode) or from the instance configuration (direct connect mode).

  NSString *appName = [currentInstance objectForKey:@"appName"];
  if (appName == nil)
    {
      NSLog(@"woStatsURL: no appName in currentInstance");
      return @"";
    }

  WORequest *request = [[self context] request];

  NSLog(@"woStatsURL: request=%@ usingWebServer=%d protocol=%@ host=%@ port=%@ "
        @"adaptorPrefix=%@ appName=%@",
        request, [request isUsingWebServer], [request urlProtocol],
        [request urlHost], [request urlPortString], [request adaptorPrefix],
        appName);

  // The prefix the apps are served under, e.g. "/WebObjects" or "/wo".
  NSString *prefix = [request adaptorPrefix];
  if (prefix == nil)
    {
      prefix = @"";
    }

  if ([request isUsingWebServer])
    {
      // Using web server: use the same host/port as GSWMonitor, replace app
      // name.
      //
      // publicHost falls back to the plain Host header, which is what the
      // Apache2 adaptor sends; urlHost only looks at the x-webobjects-*
      // headers and returns nil for a path-only URI.
      NSString *protocol = [request urlProtocol];
      NSString *host = [request publicHost];
      NSString *port = [request urlPortString];

      // The adaptor sends the port in a plain server_port header; urlPortString
      // only reads the URI and the x-webobjects-* headers, so it reports 0
      // here. Pick up the plain header as a fallback.
      if (port == nil || [port intValue] == 0)
        {
          port = [request headerForKey:@"server_port"];
        }

      if (protocol == nil || host == nil)
        {
          NSLog(@"woStatsURL: protocol or host is nil, returning empty");
          return @"";
        }

      // Ask the adaptor for the app's instance number; fall back to 0 when
      // the status endpoint is unavailable or does not list the app.
      int instanceNumber = 0;
      if ([port length] > 0)
        {
          NSDictionary *numbers = [[GSWMonitorController sharedController]
            apache2InstanceNumbersOnHost:host
                                    port:[port intValue]];
          NSNumber     *number = [numbers objectForKey:appName];
          if (number != nil)
            {
              instanceNumber = [number intValue];
            }
        }

      // Build URL:
      // protocol://host:port<prefix>/AppName.woa/<instance>/wa/WOStats
      if (port != nil && [port length] > 0)
        {
          NSString *url = [NSString
            stringWithFormat:@"%@://%@:%@%@/%@.woa/%d/wa/WOStats", protocol,
                             host, port, prefix, appName, instanceNumber];
          NSLog(@"woStatsURL: returning %@", url);
          return url;
        }
      else
        {
          NSString *url = [NSString
            stringWithFormat:@"%@://%@%@/%@.woa/%d/wa/WOStats", protocol, host,
                             prefix, appName, instanceNumber];
          NSLog(@"woStatsURL: returning %@", url);
          return url;
        }
    }
  else
    {
      // Direct connect: use the instance's host and port, and the protocol
      // and prefix of the request that reached GSWMonitor.
      NSString *host = [currentInstance objectForKey:@"host"];
      NSString *port = [currentInstance objectForKey:@"port"];

      if (host == nil || port == nil)
        {
          NSLog(@"woStatsURL: direct connect but instance host/port is nil "
                @"(host=%@ port=%@)",
                host, port);
          return @"";
        }

      NSString *protocol = [request urlProtocol];

      NSString *url =
        [NSString stringWithFormat:@"%@://%@:%@%@/%@.woa/0/wa/WOStats",
                                   protocol, host, port, prefix, appName];
      NSLog(@"woStatsURL: returning %@", url);
      return url;
    }
}

- (NSString *)autoRecoverLabel
{
  id autoRecover = [currentInstance objectForKey:@"autoRecover"];

  if (autoRecover == nil)
    {
      return @"Disabled";
    }

  return [autoRecover boolValue] ? @"Enabled" : @"Disabled";
}

- (NSString *)refuseNewSessionsLabel
{
  id refuseSessions = [currentInstance objectForKey:@"refuseNewSessions"];

  if (refuseSessions == nil)
    {
      return @"No";
    }

  return [refuseSessions boolValue] ? @"Yes" : @"No";
}

- (NSString *)schedulingLabel
{
  id scheduling = [currentInstance objectForKey:@"scheduling"];

  if (scheduling == nil)
    {
      return @"Disabled";
    }

  return [scheduling boolValue] ? @"Enabled" : @"Disabled";
}

- (NSString *)nextShutdown
{
  // The scheduling info is not stored in the configuration, so there is
  // no next-shutdown time to report.
  return @"N/A";
}

- (BOOL)hasInstances
{
  return ([[self instances] count] > 0);
}

- (BOOL)isRefreshEnabled
{
  return ([[self refreshRate] doubleValue] > 0);
}

//--------------------------------------------------------------------
// Per-instance statistics
//
// These read the statistics sub-dictionary of the current instance (the row
// being rendered by the repetition) and return the display string for the
// corresponding statistics column.

- (NSString *)transactionsForCurrentInstance
{
  NSDictionary *stats = [self statisticsForInstance:currentInstance];
  NSInteger     count = [self integerForStatistic:@"TotalTransactions"
                                 inDictionary:stats];

  return [NSString stringWithFormat:@"%ld", (long) count];
}

- (NSString *)activeSessionsForCurrentInstance
{
  NSDictionary *stats = [self statisticsForInstance:currentInstance];
  NSInteger     count = [self integerForStatistic:@"ActiveSessions"
                                 inDictionary:stats];

  return [NSString stringWithFormat:@"%ld", (long) count];
}

- (NSString *)averageTransactionTimeForCurrentInstance
{
  return [self averageStatistic:@"AverageTransactionTime"
                    forInstance:currentInstance];
}

- (NSString *)averageIdleTimeForCurrentInstance
{
  return [self averageStatistic:@"Avg. Idle Time" forInstance:currentInstance];
}

- (NSString *)averageStatistic:(NSString *)name
                   forInstance:(NSDictionary *)instance
{
  NSDictionary *stats = [self statisticsForInstance:instance];
  double        value = [self doubleForStatistic:name inDictionary:stats];

  return [NSString stringWithFormat:@"%.1f", value];
}

//--------------------------------------------------------------------
// Statistics totals

- (NSString *)totalTransactions
{
  return [self totalTransactionsForInstances:[self instances]];
}

- (NSString *)totalActiveSessions
{
  return [self totalActiveSessionsForInstances:[self instances]];
}

- (NSString *)totalAverageTransaction
{
  return [self averageTransactionTimeForInstances:[self instances]];
}

- (NSString *)totalAverageIdleTime
{
  return [self averageIdleTimeForInstances:[self instances]];
}

- (NSString *)actualRatePerMinute
{
  return [self ratePerMinuteForInstances:[self instances]];
}

- (NSString *)totalTransactionsForActiveInstances
{
  return [self totalTransactionsForInstances:[self activeInstances]];
}

- (NSString *)activeSessionsForActiveInstances
{
  return [self totalActiveSessionsForInstances:[self activeInstances]];
}

//--------------------------------------------------------------------
// Statistics helpers

- (NSArray *)activeInstances
{
  NSMutableArray *result = [NSMutableArray array];
  NSArray        *instanceList = [self instances];

  NSUInteger i;
  for (i = 0; i < [instanceList count]; i++)
    {
      NSDictionary *instance = [instanceList objectAtIndex:i];

      if ([self isRunningInstance:instance])
        {
          [result addObject:instance];
        }
    }

  return result;
}

- (NSDictionary *)statisticsForInstance:(NSDictionary *)instance
{
  return [instance objectForKey:@"statistics"];
}

- (double)doubleForStatistic:(NSString *)name
                inDictionary:(NSDictionary *)dictionary
{
  id value = [dictionary objectForKey:name];

  if ([value isKindOfClass:[NSString class]])
    {
      return [value doubleValue];
    }

  if ([value isKindOfClass:[NSNumber class]])
    {
      return [value doubleValue];
    }

  return 0.0;
}

- (NSInteger)integerForStatistic:(NSString *)name
                    inDictionary:(NSDictionary *)dictionary
{
  id value = [dictionary objectForKey:name];

  if ([value isKindOfClass:[NSString class]])
    {
      return [value integerValue];
    }

  if ([value isKindOfClass:[NSNumber class]])
    {
      return [value integerValue];
    }

  return 0;
}

- (NSString *)totalTransactionsForInstances:(NSArray *)instancesArray
{
  long long total = 0;

  NSUInteger i;
  for (i = 0; i < [instancesArray count]; i++)
    {
      NSDictionary *instance = [instancesArray objectAtIndex:i];
      NSDictionary *stats = [self statisticsForInstance:instance];

      total += [self integerForStatistic:@"TotalTransactions"
                            inDictionary:stats];
    }

  return [NSString stringWithFormat:@"%lld", total];
}

- (NSString *)totalActiveSessionsForInstances:(NSArray *)instancesArray
{
  long long total = 0;

  NSUInteger i;
  for (i = 0; i < [instancesArray count]; i++)
    {
      NSDictionary *instance = [instancesArray objectAtIndex:i];
      NSDictionary *stats = [self statisticsForInstance:instance];

      total += [self integerForStatistic:@"ActiveSessions" inDictionary:stats];
    }

  return [NSString stringWithFormat:@"%lld", total];
}

- (NSString *)averageTransactionTimeForInstances:(NSArray *)instancesArray
{
  return [self averageStatistic:@"AverageTransactionTime"
                   forInstances:instancesArray];
}

- (NSString *)averageIdleTimeForInstances:(NSArray *)instancesArray
{
  return [self averageStatistic:@"Avg. Idle Time" forInstances:instancesArray];
}

- (NSString *)averageStatistic:(NSString *)name
                  forInstances:(NSArray *)instancesArray
{
  double total = 0.0;
  int    count = 0;

  NSUInteger i;
  for (i = 0; i < [instancesArray count]; i++)
    {
      NSDictionary *instance = [instancesArray objectAtIndex:i];
      NSDictionary *stats = [self statisticsForInstance:instance];

      double value = [self doubleForStatistic:name inDictionary:stats];
      if (value > 0)
        {
          total += value;
          count++;
        }
    }

  if (count == 0)
    {
      return @"0.0";
    }

  return [NSString stringWithFormat:@"%.1f", (total / count)];
}

- (NSString *)ratePerMinuteForInstances:(NSArray *)instancesArray
{
  double sum = 0;
  int    count = 0;

  NSUInteger i;
  for (i = 0; i < [instancesArray count]; i++)
    {
      NSDictionary *instance = [instancesArray objectAtIndex:i];
      NSDictionary *stats = [self statisticsForInstance:instance];

      double rate = [self doubleForStatistic:@"Transaction Rate"
                                inDictionary:stats];
      if (rate > 0)
        {
          sum += rate;
          count++;
        }
    }

  if (count == 0 || sum == 0)
    {
      return @"0.0";
    }

  return [NSString stringWithFormat:@"%.1f", (sum / count)];
}

//--------------------------------------------------------------------
// Navigation and refresh

- (id)hostsPageClicked
{
  return [self pageWithName:@"HostsPage"];
}

- (id)refreshClicked
{
  return self;
}

- (NSString *)refreshRate
{
  // The site's view refresh rate is stored in the site config.
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSDictionary     *site = [config siteDictionary];

  id rate = [site objectForKey:@"viewRefreshRate"];

  if (rate == nil)
    {
      return [NSString
        stringWithFormat:@"%.1f", GSWMonitorAppDetailDefaultRefreshRate];
    }

  return [NSString stringWithFormat:@"%@", rate];
}

- (NSString *)refreshScript
{
  double rate = [[self refreshRate] doubleValue];

  if (rate <= 0)
    {
      rate = GSWMonitorAppDetailDefaultRefreshRate;
    }

  long long milliseconds = (long long) (rate * 1000);

  return
    [NSString stringWithFormat:
                @"setTimeout(function() { window.location.reload(); }, %lld);",
                milliseconds];
}

//--------------------------------------------------------------------
// Memory management

- (void)dealloc
{
  RELEASE(currentApplication);
  RELEASE(instances);
  RELEASE(currentInstance);
  RELEASE(selectedInstanceKeys);
  RELEASE(instanceNameFilterValue);
  RELEASE(filterErrorMessage);
  RELEASE(portToAdd);
  RELEASE(selectedHost);
  RELEASE(errorMessage);
  RELEASE(noticeMessage);
  RELEASE(currentHost);

  [super dealloc];
}

@end
