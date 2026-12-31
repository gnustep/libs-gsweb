/** GSWMonitorController.m - <title>GSWMonitor: REST Controller Class</title>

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

#import "GSWMonitorController.h"
#import "GSWMonitorConfig.h"

// Default port on which a GSWTaskD listens for REST requests.
#define GSWMonitorControllerPort 1085

// Timeout (seconds) for a single REST call to a GSWTaskD.
#define GSWMonitorControllerTimeout 3.0

// Interval (seconds) between scheduled refreshes of all hosts.
#define GSWMonitorControllerRefreshInterval 60.0

@implementation GSWMonitorController

//--------------------------------------------------------------------
// Singleton instance

static GSWMonitorController *_sharedController = nil;

+ (GSWMonitorController *)sharedController
{
  if (!_sharedController)
    {
      _sharedController = [[GSWMonitorController alloc] init];
    }
  return _sharedController;
}

//--------------------------------------------------------------------
// Initialization

- (id)init
{
  self = [super init];
  if (self)
    {
      _hostStatus = [[NSMutableDictionary alloc] init];
      _apache2Status = [[NSMutableDictionary alloc] init];
      _refreshTimer = nil;
    }
  return self;
}

- (void)dealloc
{
  if (_refreshTimer)
    {
      [_refreshTimer invalidate];
      RELEASE(_refreshTimer);
      _refreshTimer = nil;
    }
  RELEASE(_hostStatus);
  RELEASE(_apache2Status);
  [super dealloc];
}

//--------------------------------------------------------------------
// Scheduled refresh

- (void)startScheduledRefresh
{
  if (_refreshTimer == nil)
    {
      _refreshTimer = [[NSTimer
        scheduledTimerWithTimeInterval:GSWMonitorControllerRefreshInterval
                                target:self
                              selector:@selector(refreshAllHosts)
                              userInfo:nil
                               repeats:YES] retain];
    }
}

- (void)stopScheduledRefresh
{
  if (_refreshTimer)
    {
      [_refreshTimer invalidate];
      RELEASE(_refreshTimer);
      _refreshTimer = nil;
    }
}

- (void)refreshAllHosts
{
  NSArray *hosts = [[GSWMonitorConfig sharedConfig] hostArray];

  ENTER_POOL
  {
    NSUInteger i;
    for (i = 0; i < [hosts count]; i++)
      {
        [self refreshHost:[hosts objectAtIndex:i]];
      }
  }
  LEAVE_POOL
}

//--------------------------------------------------------------------
// Per-host cache

- (NSDictionary *)statusForHost:(NSString *)host
{
  if (host == nil)
    {
      return nil;
    }

  NSDictionary *result = [_hostStatus objectForKey:host];

  if (result == nil)
    {
      // No entry for this host yet: query it right away so the
      // first read of a brand-new host isn't empty.
      [self refreshHost:host];
      result = [_hostStatus objectForKey:host];
    }

  return result;
}

- (void)refreshHost:(NSString *)host
{
  if (host == nil)
    {
      return;
    }

  BOOL wasAvailable = NO;
  // Default to an empty instance list. This is what gets stored on
  // failure, and it is also the fallback if the response has no
  // "instances" key. NSMutableDictionary rejects nil, so this must
  // never be nil when it is stored below.
  NSArray *instances = [NSArray array];

  // Build URL string
  NSString *urlString = [NSString
    stringWithFormat:@"http://%@:%d/list", host, GSWMonitorControllerPort];

  NSURL               *url = [NSURL URLWithString:urlString];
  NSMutableURLRequest *request =
    [NSMutableURLRequest requestWithURL:url
                            cachePolicy:NSURLRequestUseProtocolCachePolicy
                        timeoutInterval:GSWMonitorControllerTimeout];
  [request setHTTPMethod:@"GET"];

  NSHTTPURLResponse *response = nil;
  NSError           *error = nil;
  NSData *responseData = [NSURLConnection sendSynchronousRequest:request
                                               returningResponse:&response
                                                           error:&error];

  if (error || !responseData)
    {
      [self logError:[NSString
                       stringWithFormat:@"REST connection to %@ failed - %@",
                                        host, error]];
    }
  else
    {
      // Parse JSON response
      NSError      *jsonError = nil;
      NSDictionary *jsonDict =
        [NSJSONSerialization JSONObjectWithData:responseData
                                        options:0
                                          error:&jsonError];

      if (jsonError || !jsonDict)
        {
          [self logError:[NSString stringWithFormat:
                                     @"REST response from %@ was not JSON - %@",
                                     host, jsonError]];
        }
      else
        {
          wasAvailable = YES;
          instances = [jsonDict objectForKey:@"instances"];
          if (instances == nil)
            {
              instances = [NSArray array];
            }
        }
    }

  // Store result in the cache
  NSMutableDictionary *status = [NSMutableDictionary dictionary];
  [status setObject:[NSNumber numberWithBool:wasAvailable] forKey:@"available"];
  [status setObject:instances forKey:@"instances"];
  [status setObject:[NSDate date] forKey:@"timestamp"];
  [_hostStatus setObject:status forKey:host];

  // Keep the configuration's instance registry in step with what this
  // host's GSWTaskD reports.
  [self syncDiscoveredInstancesForHost:host];

  [self logMessage:[NSString
                     stringWithFormat:
                       @"Updated status for %@: available=%@, instances=%lu",
                       host, (wasAvailable ? @"YES" : @"NO"),
                       (unsigned long) [instances count]]];
}

- (void)forgetHost:(NSString *)host
{
  if (host && [_hostStatus objectForKey:host] != nil)
    {
      [_hostStatus removeObjectForKey:host];
    }
}

//--------------------------------------------------------------------
// Host list

- (NSArray *)allHosts
{
  return [[GSWMonitorConfig sharedConfig] hostArray];
}

- (BOOL)isHostAvailable:(NSString *)host
{
  NSDictionary *status = [self statusForHost:host];
  return (status && [[status objectForKey:@"available"] boolValue]);
}

//--------------------------------------------------------------------
// Instance access

// GSWTaskD reports the instance state in lowercase (e.g. "running",
// "not running"); compare case-insensitively so the monitor matches the
// taskd's vocabulary.
- (BOOL)isRunningState:(id)state
{
  return ([state isKindOfClass:[NSString class]] &&
          [state caseInsensitiveCompare:@"running"] == NSOrderedSame);
}

- (NSArray *)availableInstancesForHost:(NSString *)host
{
  NSArray *instances = [[self statusForHost:host] objectForKey:@"instances"];
  return instances ? instances : [NSArray array];
}

- (NSArray *)runningInstancesForHost:(NSString *)host
{
  NSMutableArray *running = [NSMutableArray array];

  for (NSDictionary *instance in [self availableInstancesForHost:host])
    {
      if ([self isRunningState:[instance objectForKey:@"state"]])
        {
          [running addObject:instance];
        }
    }

  return running;
}

- (NSUInteger)instanceCountForHost:(NSString *)host
{
  return [[self availableInstancesForHost:host] count];
}

//--------------------------------------------------------------------
// Apache2 adaptor status
//
// The Apache2 adaptor module is the authority on instance numbers: the
// instance number is part of the URL prefix it is configured with for each
// published app. Its status endpoint serves JSON at
// /wo/status?format=json:
//
//   {"showApps": true,
//    "apps": [{"name": "MyApp", "instance": 1, "host": "127.0.0.1",
//              "port": 8080, ...}, ...]}
//
// The ?format=json argument is accepted but not required (the endpoint
// always answers JSON); we pass it explicitly so the intent is clear.

- (NSDictionary *)apache2InstanceNumbersOnHost:(NSString *)host port:(int)port
{
  if (host == nil || port <= 0)
    {
      return nil;
    }

  NSString *cacheKey = [NSString stringWithFormat:@"%@:%d", host, port];

  // Serve a fresh cache entry: the adaptor's configuration rarely changes,
  // so one query per refresh interval is plenty. Failures are cached too
  // (as an empty mapping), so a downed adaptor is not re-queried on every
  // page render.
  NSDictionary *cached = [_apache2Status objectForKey:cacheKey];
  NSDate       *cachedAt = [cached objectForKey:@"timestamp"];
  if (cached != nil && cachedAt != nil
      && -[cachedAt timeIntervalSinceNow] < GSWMonitorControllerRefreshInterval)
    {
      return [cached objectForKey:@"instanceNumbers"];
    }

  NSString *urlString = [NSString
    stringWithFormat:@"http://%@:%d/wo/status?format=json", host, port];

  NSURL               *url = [NSURL URLWithString:urlString];
  NSMutableURLRequest *request =
    [NSMutableURLRequest requestWithURL:url
                            cachePolicy:NSURLRequestUseProtocolCachePolicy
                        timeoutInterval:GSWMonitorControllerTimeout];
  [request setHTTPMethod:@"GET"];

  NSData       *responseData = [self sendDataWithRequest:request onHost:host];
  NSDictionary *instanceNumbers = nil;

  if (responseData)
    {
      NSError *jsonError = nil;
      id       result = [NSJSONSerialization JSONObjectWithData:responseData
                                                  options:0
                                                    error:&jsonError];

      if (jsonError != nil || ![result isKindOfClass:[NSDictionary class]])
        {
          [self logError:[NSString
                           stringWithFormat:@"Apache2 status response from %@ "
                                            @"was not JSON - %@",
                                            host, jsonError]];
        }
      else
        {
          NSArray *apps = [result objectForKey:@"apps"];
          if ([apps isKindOfClass:[NSArray class]])
            {
              NSMutableDictionary *numbers = [NSMutableDictionary dictionary];

              NSUInteger i;
              for (i = 0; i < [apps count]; i++)
                {
                  NSDictionary *app = [apps objectAtIndex:i];
                  NSString     *name = [app objectForKey:@"name"];
                  NSNumber     *instance = [app objectForKey:@"instance"];

                  if ([name isKindOfClass:[NSString class]] &&
                      [instance isKindOfClass:[NSNumber class]])
                    {
                      [numbers setObject:instance forKey:name];
                    }
                }

              instanceNumbers = numbers;
            }
        }
    }

  if (instanceNumbers == nil)
    {
      instanceNumbers = [NSDictionary dictionary];
    }

  NSMutableDictionary *entry = [NSMutableDictionary dictionary];
  [entry setObject:instanceNumbers forKey:@"instanceNumbers"];
  [entry setObject:[NSDate date] forKey:@"timestamp"];
  [_apache2Status setObject:entry forKey:cacheKey];

  return instanceNumbers;
}

//--------------------------------------------------------------------
// Instance management
//
// Each method issues the REST command that matches its name to the
// instance's host:port. The REST contract (GSWTaskdRESTHandler) is:
//   GET  /list                        -> {"instances": [...]}
//   GET  /details/<app>/<host>/<port> -> the instance's detail dictionary
//   POST /launch/<app>/<host>/<port>  -> start the instance
//   POST /terminate/<app>/<host>/<port> -> stop the instance
//   POST /restart/<app>/<host>/<port> -> stop then start the instance
//   POST /kill/<app>/<host>/<port>    -> force-stop the instance
// An instance is identified by the combination (host, appName, port): a
// machine can bind the same app to the same port on several interfaces.
//
// GSWTaskD binds to all interfaces but only accepts connections from
// loopback, local-machine addresses, and the configured WOMonitorHost. So
// <host> (the instance's bind host) is both the REST target
// (http://<host>:1085) and the address the app binds to, as long as the
// monitor runs on the same machine as the taskd. See the "GSWTaskD's listen
// address vs. an app's bind host" section in the parent AGENTS.md.

- (BOOL)startInstance:(NSString *)appName
                 port:(NSString *)port
               onHost:(NSString *)host
{
  return [self sendInstanceCommand:@"launch"
                           appName:appName
                              port:port
                            onHost:host];
}

- (BOOL)stopInstance:(NSString *)appName
                port:(NSString *)port
              onHost:(NSString *)host
{
  return [self sendInstanceCommand:@"terminate"
                           appName:appName
                              port:port
                            onHost:host];
}

- (BOOL)restartInstance:(NSString *)appName
                   port:(NSString *)port
                 onHost:(NSString *)host
{
  [self sendInstanceCommand:@"terminate" appName:appName port:port onHost:host];
  return [self sendInstanceCommand:@"launch"
                           appName:appName
                              port:port
                            onHost:host];
}

- (BOOL)killInstance:(NSString *)appName
                port:(NSString *)port
              onHost:(NSString *)host
{
  return [self sendInstanceCommand:@"kill"
                           appName:appName
                              port:port
                            onHost:host];
}

//--------------------------------------------------------------------
// Graceful session control (via GSWTaskD)
//
// These issue the /refuse and /accept REST command to the host's GSWTaskD.
// The taskd forwards the command to the application's GSWeb admin endpoint
// (http://<bindHost>:<appPort>/womp/instanceRequest?command=<cmd>, see
// GSWAdminAction in GSWeb), so the monitor never talks to the application
// directly. The commands are graceful: refuse makes the app stop creating
// new sessions (existing sessions drain), accept lets it take new sessions
// again. They work for instances that registered through a lifebeat and
// that taskd did not launch itself.

- (BOOL)refuseNewSessionsForInstance:(NSString *)appName
                                port:(NSString *)port
                              onHost:(NSString *)host
{
  return [self sendInstanceCommand:@"refuse"
                           appName:appName
                              port:port
                            onHost:host];
}

- (BOOL)acceptNewSessionsForInstance:(NSString *)appName
                                port:(NSString *)port
                              onHost:(NSString *)host
{
  return [self sendInstanceCommand:@"accept"
                           appName:appName
                              port:port
                            onHost:host];
}

- (void)updateCachedRefuseNewSessions:(BOOL)refuse
                              appName:(NSString *)appName
                                 port:(NSString *)port
{
  if (appName == nil || port == nil)
    {
      return;
    }

  // The cache is keyed by the taskd's REST address, while the instance is
  // identified by (appName, port) - the same rule liveInstanceForAppName:
  // uses. Walk every configured taskd's cache and update the matching
  // instance so the next page render shows the new state right away,
  // without waiting for the scheduled /list refresh.
  NSArray *hosts = [self allHosts];

  NSUInteger i;
  for (i = 0; i < [hosts count]; i++)
    {
      NSString     *cacheHost = [hosts objectAtIndex:i];
      NSDictionary *status = [_hostStatus objectForKey:cacheHost];
      if (status == nil)
        {
          continue;
        }

      NSArray *instances = [status objectForKey:@"instances"];
      if (instances == nil)
        {
          continue;
        }

      NSMutableArray *updatedInstances = nil;

      NSUInteger j;
      for (j = 0; j < [instances count]; j++)
        {
          NSDictionary *instance = [instances objectAtIndex:j];
          id            livePort = [instance objectForKey:@"port"];

          if ([instance isKindOfClass:[NSDictionary class]] &&
              [[instance objectForKey:@"appName"] isEqual:appName]
              && livePort != nil &&
              [livePort integerValue] == [port integerValue])
            {
              if (updatedInstances == nil)
                {
                  updatedInstances = [instances mutableCopy];
                }

              NSMutableDictionary *updated = [instance mutableCopy];
              [updated setObject:[NSNumber numberWithBool:refuse]
                          forKey:@"refuseNewSessions"];
              [updatedInstances replaceObjectAtIndex:j withObject:updated];
            }
        }

      if (updatedInstances != nil)
        {
          NSMutableDictionary *newStatus = [status mutableCopy];
          [newStatus setObject:updatedInstances forKey:@"instances"];
          [_hostStatus setObject:newStatus forKey:cacheHost];
        }
    }
}

- (NSString *)instanceStatus:(NSString *)appName
                        port:(NSString *)port
                      onHost:(NSString *)host
{
  NSDictionary *details = [self instanceDetails:appName port:port onHost:host];
  if (details)
    {
      return [details objectForKey:@"state"];
    }
  return @"not running";
}

- (NSDictionary *)instanceStatistics:(NSString *)appName
                                port:(NSString *)port
                              onHost:(NSString *)host
{
  NSDictionary *details = [self instanceDetails:appName port:port onHost:host];

  if (details)
    {
      NSDictionary *stats = [details objectForKey:@"statistics"];
      if (stats)
        {
          return stats;
        }
    }

  return [NSDictionary dictionary];
}

//--------------------------------------------------------------------
// Instance REST helpers

- (NSString *)instanceRestPath:(NSString *)command
                       appName:(NSString *)appName
                          host:(NSString *)host
                          port:(NSString *)port
{
  return
    [NSString stringWithFormat:@"/%@/%@/%@/%@", command, appName, host, port];
}

- (NSDictionary *)instanceDetails:(NSString *)appName
                             port:(NSString *)port
                           onHost:(NSString *)host
{
  if (host == nil || appName == nil || port == nil)
    {
      return nil;
    }

  NSString *path = [self instanceRestPath:@"details"
                                  appName:appName
                                     host:host
                                     port:port];
  NSData   *jsonData = [self restDataGettingPath:path onHost:host];

  if (jsonData)
    {
      NSError *jsonError = nil;
      id       result = [NSJSONSerialization JSONObjectWithData:jsonData
                                                  options:0
                                                    error:&jsonError];

      if (jsonError == nil && [result isKindOfClass:[NSDictionary class]])
        {
          return result;
        }
      else
        {
          [self
            logError:[NSString
                       stringWithFormat:@"REST response from %@ for "
                                        @"/details/%@/%@/%@ was not JSON - %@",
                                        host, appName, host, port, jsonError]];
        }
    }

  return nil;
}

// POST /launch, /terminate, /kill with the given command name.
// Returns YES when the host answered (any HTTP response), NO when the
// REST connection failed (unknown host, timed out, refused, ...).
- (BOOL)sendInstanceCommand:(NSString *)command
                    appName:(NSString *)appName
                       port:(NSString *)port
                     onHost:(NSString *)host
{
  if (host == nil || appName == nil || port == nil)
    {
      return NO;
    }

  NSString *path = [self instanceRestPath:command
                                  appName:appName
                                     host:host
                                     port:port];
  NSData   *jsonData = [self restDataPostToPath:path onHost:host];

  // The command response body is plain text (e.g. "GSWTaskD: Started
  // MyApp on port 8080"); any answered request means the host was
  // reachable. A failed connection returns nil.
  return (jsonData != nil);
}

//--------------------------------------------------------------------
// REST transport

- (NSData *)restDataGettingPath:(NSString *)path onHost:(NSString *)host
{
  NSString *urlString = [NSString
    stringWithFormat:@"http://%@:%d%@", host, GSWMonitorControllerPort, path];

  NSURL               *url = [NSURL URLWithString:urlString];
  NSMutableURLRequest *request =
    [NSMutableURLRequest requestWithURL:url
                            cachePolicy:NSURLRequestUseProtocolCachePolicy
                        timeoutInterval:GSWMonitorControllerTimeout];
  [request setHTTPMethod:@"GET"];

  return [self sendDataWithRequest:request onHost:host];
}

- (NSData *)restDataPostToPath:(NSString *)path onHost:(NSString *)host
{
  NSString *urlString = [NSString
    stringWithFormat:@"http://%@:%d%@", host, GSWMonitorControllerPort, path];

  NSURL               *url = [NSURL URLWithString:urlString];
  NSMutableURLRequest *request =
    [NSMutableURLRequest requestWithURL:url
                            cachePolicy:NSURLRequestUseProtocolCachePolicy
                        timeoutInterval:GSWMonitorControllerTimeout];
  [request setHTTPMethod:@"POST"];

  return [self sendDataWithRequest:request onHost:host];
}

- (NSData *)sendDataWithRequest:(NSMutableURLRequest *)request
                         onHost:(NSString *)host
{
  NSHTTPURLResponse *response = nil;
  NSError           *error = nil;
  NSData *responseData = [NSURLConnection sendSynchronousRequest:request
                                               returningResponse:&response
                                                           error:&error];

  if (error || !responseData)
    {
      [self logError:[NSString
                       stringWithFormat:@"REST connection to %@ failed - %@",
                                        host, error]];
      return nil;
    }

  return responseData;
}

//--------------------------------------------------------------------
// Application access

- (NSArray *)allApplications
{
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  return [config applicationArray];
}

// Identity key for an instance reported by a taskd: (bindHost, appName,
// port), the instance identity of the REST contract. The port is
// normalized to a number: the config holds it as a string while older
// taskd builds may report it as a JSON number.
- (NSString *)instanceIdentityKeyForInstance:(NSDictionary *)instance
{
  id host = [instance objectForKey:@"host"];
  id appName = [instance objectForKey:@"appName"];
  id port = [instance objectForKey:@"port"];

  if (host == nil || appName == nil || port == nil)
    {
      return nil;
    }

  return [NSString
    stringWithFormat:@"%@|%@|%lld", host, appName, [port longLongValue]];
}

// Collect instances from every configured host's cache, deduped by
// instance identity (bindHost, appName, port). Two configured hosts can
// reach the same GSWTaskD (e.g. "localhost" and the machine's own
// address), so the same instance may show up in more than one host's
// cache; each identity is collected only once. When appName is non-nil,
// only instances of that application are collected.
- (NSArray *)uniqueInstancesAcrossHostsForApplication:(NSString *)appName
{
  NSMutableArray *result = [NSMutableArray array];

  NSArray      *hosts = [[GSWMonitorConfig sharedConfig] hostArray];
  NSMutableSet *seenIdentities = [NSMutableSet set];

  NSUInteger i;
  for (i = 0; i < [hosts count]; i++)
    {
      NSString *host = [hosts objectAtIndex:i];

      NSArray *instances =
        [[self statusForHost:host] objectForKey:@"instances"];
      if (instances == nil)
        {
          continue;
        }

      NSUInteger j;
      for (j = 0; j < [instances count]; j++)
        {
          NSDictionary *instance = [instances objectAtIndex:j];

          if (![instance isKindOfClass:[NSDictionary class]])
            {
              continue;
            }

          if (appName != nil
              && ![[instance objectForKey:@"appName"] isEqual:appName])
            {
              continue;
            }

          NSString *identity = [self instanceIdentityKeyForInstance:instance];

          if (identity == nil || ![seenIdentities containsObject:identity])
            {
              if (identity != nil)
                {
                  [seenIdentities addObject:identity];
                }
              [result addObject:instance];
            }
        }
    }

  return result;
}

- (NSArray *)allInstancesForApplication:(NSString *)appName
{
  if (appName == nil)
    {
      return [NSArray array];
    }

  return [self uniqueInstancesAcrossHostsForApplication:appName];
}

- (NSDictionary *)liveInstanceForAppName:(NSString *)appName
                                    port:(NSString *)port
{
  if (appName == nil || port == nil)
    {
      return nil;
    }

  // The instance's bind host is NOT the taskd's REST address: GSWTaskD only
  // listens on localhost, so the live instance cannot be found by querying
  // the bind host. Instead search the per-host cache of every configured
  // taskd and match on (appName, port), the same rule as
  // allInstancesForApplication:. The port is compared as a number: the
  // config holds it as a string while a taskd may report it as a JSON
  // number.
  NSArray *hosts = [self allHosts];

  NSUInteger i;
  for (i = 0; i < [hosts count]; i++)
    {
      NSString *host = [hosts objectAtIndex:i];

      NSArray *instances =
        [[self statusForHost:host] objectForKey:@"instances"];
      if (instances == nil)
        {
          continue;
        }

      NSUInteger j;
      for (j = 0; j < [instances count]; j++)
        {
          NSDictionary *instance = [instances objectAtIndex:j];

          id livePort = [instance objectForKey:@"port"];

          if ([instance isKindOfClass:[NSDictionary class]] &&
              [[instance objectForKey:@"appName"] isEqual:appName]
              && livePort != nil &&
              [livePort integerValue] == [port integerValue])
            {
              return instance;
            }
        }
    }

  return nil;
}

- (NSUInteger)runningInstanceCountForApplication:(NSString *)appName
{
  NSUInteger count = 0;

  NSArray *instances = [self allInstancesForApplication:appName];

  NSUInteger i;
  for (i = 0; i < [instances count]; i++)
    {
      NSDictionary *instance = [instances objectAtIndex:i];

      if ([instance isKindOfClass:[NSDictionary class]] &&
          [self isRunningState:[instance objectForKey:@"state"]])
        {
          count++;
        }
    }

  return count;
}

- (BOOL)isApplicationRunning:(NSString *)appName
{
  return ([self runningInstanceCountForApplication:appName] > 0);
}

// Total number of running instances the monitor knows about, computed
// directly from the per-host caches: every instance in "running" state
// across all configured hosts, deduped by identity. This is independent
// of the configured application list, so an instance whose application
// is not (or no longer) in the list still counts.
- (NSUInteger)runningInstanceCount
{
  NSUInteger count = 0;

  NSArray *instances = [self uniqueInstancesAcrossHostsForApplication:nil];

  NSUInteger i;
  for (i = 0; i < [instances count]; i++)
    {
      NSDictionary *instance = [instances objectAtIndex:i];

      if ([self isRunningState:[instance objectForKey:@"state"]])
        {
          count++;
        }
    }

  return count;
}

//--------------------------------------------------------------------
// Discovery sync
//
// The sync is additive only: it adds discovered instances to the config and
// updates their live fields, but never removes entries and never clobbers
// the user's settings (autoStart, args).

- (void)syncDiscoveredInstancesForHost:(NSString *)host
{
  if (host == nil)
    {
      return;
    }

  // Read the host's cached instance list.
  NSArray *instances =
    [[_hostStatus objectForKey:host] objectForKey:@"instances"];
  if (instances == nil)
    {
      instances = [NSArray array];
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];

  NSUInteger i;
  for (i = 0; i < [instances count]; i++)
    {
      NSDictionary *discovered = [instances objectAtIndex:i];

      if (![discovered isKindOfClass:[NSDictionary class]])
        {
          continue;
        }

      NSString *appName = [discovered objectForKey:@"appName"];
      if (appName == nil)
        {
          continue;
        }

      // The taskd reports the host each instance is bound to; that host is
      // part of the instance identity and is what the UI displays and the
      // REST commands need. Fall back to the taskd's own host when the
      // report has none.
      NSString *reportedHost = [discovered objectForKey:@"host"];
      if (reportedHost == nil)
        {
          reportedHost = host;
        }

      // Look for a config instance entry with the same identity. The sync
      // is scoped to this host's taskd, so the match is on (appName, port)
      // - the same rule addInstanceClicked uses. The stored host must not
      // take part in the match: it may be stale (an older discovery run
      // recorded "localhost" while the taskd reports the real bind host),
      // and matching on it would miss the entry and add a duplicate.
      id       app = [config applicationWithName:appName];
      NSArray *configured = [config instancesForApplication:app];

      NSDictionary *match = nil;
      NSUInteger    j;
      for (j = 0; j < [configured count]; j++)
        {
          NSDictionary *instance = [configured objectAtIndex:j];

          // Match on (appName, port). The port is compared as a
          // number: the config holds it as a string, and older taskd
          // builds may report it as a JSON number.
          id configPort = [instance objectForKey:@"port"];
          id discoveredPort = [discovered objectForKey:@"port"];

          if ([instance isKindOfClass:[NSDictionary class]] &&
              [[instance objectForKey:@"appName"] isEqual:appName]
              && configPort != nil && discoveredPort != nil &&
              [configPort integerValue] == [discoveredPort integerValue])
            {
              match = instance;
              break;
            }
        }

      if (match != nil)
        {
          // Same entry: update its live fields, but leave the user's
          // settings (autoStart, args) untouched.
          NSMutableDictionary *merged = [match mutableCopy];

          // The bind host is live data reported by the taskd, not a user
          // setting: refresh it so a stale entry (e.g. "localhost" from an
          // older discovery run) converges to the real bind host.
          if (![[match objectForKey:@"host"] isEqual:reportedHost])
            {
              [merged setObject:reportedHost forKey:@"host"];
            }

          NSString *state = [discovered objectForKey:@"state"];
          if (state != nil)
            {
              [merged setObject:state forKey:@"state"];
            }

          NSDictionary *statistics = [discovered objectForKey:@"statistics"];
          if (statistics != nil)
            {
              [merged setObject:statistics forKey:@"statistics"];
            }

          // The merged entry may carry a different host than the stored
          // one, so locate the entry by the OLD identity: updateInstance:
          // matches on the new entry's identity and would miss.
          [config replaceInstance:match
                     withInstance:merged
                    inApplication:appName];
        }
      else
        {
          // New instance: create the entry with the observed values and
          // autoStart off (the app is known but does not launch on boot;
          // the user can flip that on later).
          NSMutableDictionary *instance = [discovered mutableCopy];

          // The taskd reports the host each instance is bound to; that host
          // is part of the instance identity and is what the REST commands
          // need. Fall back to the taskd's own host when the report has
          // none.
          if ([instance objectForKey:@"host"] == nil)
            {
              [instance setObject:host forKey:@"host"];
            }

          // Normalize the port to a string so the config holds a
          // consistent port type (the REST commands and the identity
          // comparisons expect a string). Current taskd builds report a
          // string; older ones report a JSON number.
          id discoveredPort = [instance objectForKey:@"port"];
          if (discoveredPort != nil)
            {
              [instance setObject:[discoveredPort description] forKey:@"port"];
            }

          [instance setObject:[NSNumber numberWithBool:NO] forKey:@"autoStart"];

          // Create the app entry first if the app name is not yet in the
          // configuration.
          if ([config applicationWithName:appName] == nil)
            {
              [config addApplicationWithName:appName];
            }

          [config addInstance:instance toApplication:appName];
        }
    }
}

//--------------------------------------------------------------------
// Logging

- (void)logMessage:(NSString *)message
{
  NSLog(@"GSWMonitor: %@", message);
}

- (void)logError:(NSString *)error
{
  NSLog(@"GSWMonitor ERROR: %@", error);
}

@end