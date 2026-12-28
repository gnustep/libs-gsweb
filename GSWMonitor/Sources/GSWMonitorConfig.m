/** GSWMonitorConfig.m - <title>GSWMonitor: Configuration Class</title>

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

#include <GNUstepBase/NSObject+GNUstepBase.h>
#import "GSWMonitorConfig.h"
#import "GSWMonitorAuth.h"

#include <netdb.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <string.h>

// Dictionary keys for site configuration
NSString *const GSWMonitorConfigSMTPhostKey = @"SMTPhost";
NSString *const GSWMonitorConfigEmailReturnAddrKey = @"emailReturnAddr";
NSString *const GSWMonitorConfigPasswordRequiredKey = @"isPasswordRequired";
NSString *const GSWMonitorConfigHostsKey = @"hosts";
NSString *const GSWMonitorConfigApplicationsKey = @"applications";
NSString *const GSWMonitorConfigUsersKey = @"users";

// Comparison function for sorting application dictionaries by name,
// case-insensitive ascending. Dictionaries without a name sort last.
static NSComparisonResult
compareApplicationsByName(id app1, id app2, void *context)
{
  NSString *name1 = nil, *name2 = nil;

  if ([app1 isKindOfClass:[NSDictionary class]])
    {
      name1 = [app1 objectForKey:@"name"];
    }
  if ([app2 isKindOfClass:[NSDictionary class]])
    {
      name2 = [app2 objectForKey:@"name"];
    }

  if (name1 == nil)
    {
      return (name2 == nil) ? (NSComparisonResult) NSOrderedSame
                            : (NSComparisonResult) NSOrderedDescending;
    }
  if (name2 == nil)
    {
      return (NSComparisonResult) NSOrderedAscending;
    }

  return [name1 compare:name2 options:NSCaseInsensitiveSearch];
}

@implementation GSWMonitorConfig

//--------------------------------------------------------------------
// Singleton instance

static GSWMonitorConfig *_sharedConfig = nil;

+ (GSWMonitorConfig *)sharedConfig
{
  if (!_sharedConfig)
    {
      _sharedConfig = [[GSWMonitorConfig alloc] init];
    }
  return _sharedConfig;
}

//--------------------------------------------------------------------
// Initialization

- (id)init
{
  self = [super init];
  if (self)
    {
      _siteConfig = [[NSMutableDictionary alloc] init];
      _hostArray = [[NSMutableArray alloc] init];
      _applicationArray = [[NSMutableArray alloc] init];
      _instanceArray = [[NSMutableArray alloc] init];
      _userArray = [[NSMutableArray alloc] init];
      _globalErrorDictionary = [[NSMutableDictionary alloc] init];
      _hasChanges = NO;

      // Set default values
      [_siteConfig setObject:@"smtp" forKey:@"SMTPhost"];
      [_siteConfig setObject:@"webobjects@" forKey:@"emailReturnAddr"];
      [_siteConfig setObject:[NSNumber numberWithBool:false]
                      forKey:@"isPasswordRequired"];

      // Load any previously persisted configuration (site config + hosts)
      [self loadFromDisk];

      NSLog(@"GSWMonitorConfig init");
    }
  return self;
}

- (void)dealloc
{
  RELEASE(_siteConfig);
  RELEASE(_hostArray);
  RELEASE(_applicationArray);
  RELEASE(_instanceArray);
  RELEASE(_userArray);
  RELEASE(_globalErrorDictionary);
  [super dealloc];
}

//--------------------------------------------------------------------
// Site-level configuration

- (NSString *)SMTPhost
{
  return [_siteConfig objectForKey:GSWMonitorConfigSMTPhostKey];
}

- (void)setSMTPhost:(NSString *)string
{
  [_siteConfig setObject:string forKey:GSWMonitorConfigSMTPhostKey];
  [self dataHasChanged];
}

- (NSString *)emailReturnAddr
{
  return [_siteConfig objectForKey:GSWMonitorConfigEmailReturnAddrKey];
}

- (void)setEmailReturnAddr:(NSString *)string
{
  [_siteConfig setObject:string forKey:GSWMonitorConfigEmailReturnAddrKey];
  [self dataHasChanged];
}

- (BOOL)isPasswordRequired
{
  // Login is required as soon as at least one user exists. The stored
  // isPasswordRequired key is kept for backward compatibility with older
  // site.json files, but the value is now derived from the user list.
  return [self hasUsers];
}

- (void)setIsPasswordRequired:(BOOL)flag
{
  [_siteConfig setObject:[NSNumber numberWithBool:flag]
                  forKey:GSWMonitorConfigPasswordRequiredKey];
  [self dataHasChanged];
}

//--------------------------------------------------------------------
// Users (authentication)

- (NSArray *)users
{
  return _userArray;
}

- (BOOL)hasUsers
{
  return [_userArray count] > 0;
}

- (id)userWithName:(NSString *)username
{
  if (username == nil)
    {
      return nil;
    }

  NSUInteger i;
  for (i = 0; i < [_userArray count]; i++)
    {
      id user = [_userArray objectAtIndex:i];

      if ([user isKindOfClass:[NSDictionary class]] &&
          [[user objectForKey:@"username"] isEqual:username])
        {
          return user;
        }
    }

  return nil;
}

- (BOOL)isAdmin:(NSString *)username
{
  id user = [self userWithName:username];

  if (user == nil)
    {
      return NO;
    }

  return [[user objectForKey:@"isAdmin"] boolValue];
}

- (BOOL)validateUser:(NSString *)username password:(NSString *)password
{
  id user = [self userWithName:username];

  if (user == nil || password == nil)
    {
      return NO;
    }

  NSString *hash = [user objectForKey:@"passwordHash"];
  return [GSWMonitorAuth verifyPassword:password againstHash:hash];
}

- (BOOL)addUserWithName:(NSString *)username
               password:(NSString *)password
                isAdmin:(BOOL)isAdmin
{
  if (username == nil || [username length] == 0)
    {
      return NO;
    }

  if ([self userWithName:username] != nil)
    {
      // Username already taken
      return NO;
    }

  NSString *hash = [GSWMonitorAuth hashPassword:password];
  if (hash == nil)
    {
      return NO;
    }

  NSMutableDictionary *user = [NSMutableDictionary
    dictionaryWithObjectsAndKeys:username, @"username", hash, @"passwordHash",
                                 [NSNumber numberWithBool:isAdmin], @"isAdmin",
                                 nil];

  [_userArray addObject:user];
  [self dataHasChanged];

  return YES;
}

- (BOOL)setPassword:(NSString *)password forUser:(NSString *)username
{
  id user = [self userWithName:username];

  if (user == nil)
    {
      return NO;
    }

  NSString *hash = [GSWMonitorAuth hashPassword:password];
  if (hash == nil)
    {
      return NO;
    }

  // The stored user dictionaries are immutable (they come from JSON); replace
  // the entry with a mutable copy carrying the new hash.
  NSUInteger i;
  for (i = 0; i < [_userArray count]; i++)
    {
      id candidate = [_userArray objectAtIndex:i];

      if (candidate == user)
        {
          NSMutableDictionary *mutableUser = [user mutableCopy];
          [mutableUser setObject:hash forKey:@"passwordHash"];
          [_userArray replaceObjectAtIndex:i withObject:mutableUser];
          [mutableUser release];
          [self dataHasChanged];
          return YES;
        }
    }

  return NO;
}

- (BOOL)setAdminFlag:(BOOL)isAdmin forUser:(NSString *)username
{
  id user = [self userWithName:username];

  if (user == nil)
    {
      return NO;
    }

  // The stored user dictionaries are immutable (they come from JSON); replace
  // the entry with a mutable copy carrying the new flag.
  NSUInteger i;
  for (i = 0; i < [_userArray count]; i++)
    {
      id candidate = [_userArray objectAtIndex:i];

      if (candidate == user)
        {
          NSMutableDictionary *mutableUser = [user mutableCopy];
          [mutableUser setObject:[NSNumber numberWithBool:isAdmin]
                          forKey:@"isAdmin"];
          [_userArray replaceObjectAtIndex:i withObject:mutableUser];
          [mutableUser release];
          [self dataHasChanged];
          return YES;
        }
    }

  return NO;
}

- (BOOL)removeUserWithName:(NSString *)username
{
  id user = [self userWithName:username];

  if (user == nil)
    {
      return NO;
    }

  [_userArray removeObjectIdenticalTo:user];
  [self dataHasChanged];

  return YES;
}

//--------------------------------------------------------------------
// Object graph accessors

- (NSArray *)hostArray
{
  return _hostArray;
}

- (NSArray *)applicationArray
{
  return _applicationArray;
}

- (NSArray *)instanceArray
{
  return _instanceArray;
}

- (id)localHost
{
  if ([_hostArray count] > 0)
    {
      return [_hostArray objectAtIndex:0];
    }
  return nil;
}

//--------------------------------------------------------------------
// Change notifications

- (BOOL)hasChanges
{
  return _hasChanges;
}

- (void)resetChanges
{
  _hasChanges = NO;
}

- (void)dataHasChanged
{
  _hasChanges = YES;
}

//--------------------------------------------------------------------
// Error collection

- (NSDictionary *)globalErrorDictionary
{
  return _globalErrorDictionary;
}

//--------------------------------------------------------------------
// Adding and deleting hosts

- (void)addHost:(id)host
{
  if (host && ![_hostArray containsObject:host])
    {
      [_hostArray addObject:host];
      [self dataHasChanged];
    }
}

- (void)removeHost:(id)host
{
  if (host && [_hostArray containsObject:host])
    {
      [_hostArray removeObject:host];
      [self dataHasChanged];
    }
}

- (NSString *)canonicalHostKey:(NSString *)host
{
  if (host == nil)
    {
      return nil;
    }

  NSString *lowered = [host lowercaseString];

  // Hardcode the localhost identity (Dave: "for localhost you can hardcode
  // it"). localhost, 127.0.0.1, and ::1 are all the same host.
  if ([lowered isEqualToString:@"localhost"] ||
      [lowered isEqualToString:@"127.0.0.1"] ||
      [lowered isEqualToString:@"::1"])
    {
      return @"127.0.0.1";
    }

  // Try to resolve the host to its IP address for canonical deduplication.
  // We use getaddrinfo, which supports both IPv4 and IPv6.
  struct addrinfo hints, *res;
  memset(&hints, 0, sizeof(hints));
  hints.ai_family = AF_UNSPEC; // IPv4 or IPv6
  hints.ai_socktype = SOCK_STREAM;

  int status = getaddrinfo([host UTF8String], NULL, &hints, &res);
  if (status == 0 && res != NULL)
    {
      // Extract the first resolved address as a string.
      char addrBuf[INET6_ADDRSTRLEN];
      if (res->ai_family == AF_INET)
        {
          struct sockaddr_in *ipv4 = (struct sockaddr_in *) res->ai_addr;
          if (inet_ntop(AF_INET, &(ipv4->sin_addr), addrBuf, sizeof(addrBuf))
              != NULL)
            {
              freeaddrinfo(res);
              return [NSString stringWithUTF8String:addrBuf];
            }
        }
      else if (res->ai_family == AF_INET6)
        {
          struct sockaddr_in6 *ipv6 = (struct sockaddr_in6 *) res->ai_addr;
          if (inet_ntop(AF_INET6, &(ipv6->sin6_addr), addrBuf, sizeof(addrBuf))
              != NULL)
            {
              freeaddrinfo(res);
              return [NSString stringWithUTF8String:addrBuf];
            }
        }
      freeaddrinfo(res);
    }

  // If resolution fails, fall back to the lowercased literal string.
  return lowered;
}

//--------------------------------------------------------------------
// Adding and deleting applications

- (void)addApplication:(id)application
{
  if (application && ![_applicationArray containsObject:application])
    {
      [_applicationArray addObject:application];
      [self dataHasChanged];
    }
}

- (void)removeApplication:(id)application
{
  if (application && [_applicationArray containsObject:application])
    {
      [_applicationArray removeObject:application];
      [self dataHasChanged];
    }
}

- (void)addApplicationWithName:(NSString *)name
{
  if (name == nil || [name length] == 0)
    {
      return;
    }

  // No-op if an application with that name already exists.
  if ([self applicationWithName:name] != nil)
    {
      return;
    }

  NSMutableDictionary *app = [NSMutableDictionary dictionary];
  [app setObject:name forKey:@"name"];
  [app setObject:[NSMutableArray array] forKey:@"instances"];
  [_applicationArray addObject:app];
  [self dataHasChanged];
}

- (void)removeApplicationWithName:(NSString *)name
{
  if (name == nil || [name length] == 0)
    {
      return;
    }

  // Find the first application with that name and remove it,
  // together with all of its instance entries.
  NSUInteger i;
  for (i = 0; i < [_applicationArray count]; i++)
    {
      id app = [_applicationArray objectAtIndex:i];

      if ([app isKindOfClass:[NSDictionary class]] &&
          [[app objectForKey:@"name"] isEqual:name])
        {
          [_applicationArray removeObjectAtIndex:i];
          [self dataHasChanged];
          return;
        }
    }
}

- (NSArray *)applicationsSortedByName
{
  return [_applicationArray sortedArrayUsingFunction:compareApplicationsByName
                                             context:nil];
}

//--------------------------------------------------------------------
// Adding and deleting instances

- (void)addInstance:(id)instance
{
  if (instance && ![_instanceArray containsObject:instance])
    {
      [_instanceArray addObject:instance];
      [self dataHasChanged];
    }
}

- (void)removeInstance:(id)instance
{
  if (instance && [_instanceArray containsObject:instance])
    {
      [_instanceArray removeObject:instance];
      [self dataHasChanged];
    }
}

- (void)addInstance:(NSDictionary *)instance toApplication:(NSString *)appName
{
  if (instance == nil || appName == nil)
    {
      return;
    }

  NSMutableDictionary *app = [self _mutableApplicationWithName:appName];
  if (app == nil)
    {
      return;
    }

  NSMutableArray *instances = [app objectForKey:@"instances"];
  if (instances == nil)
    {
      instances = [NSMutableArray array];
      [app setObject:instances forKey:@"instances"];
    }

  // Only add the entry if it is not already stored for this application.
  if (![instances containsObject:instance])
    {
      [instances addObject:instance];
      [self dataHasChanged];
    }
}

- (void)removeInstance:(NSDictionary *)instance
       fromApplication:(NSString *)appName
{
  if (instance == nil || appName == nil)
    {
      return;
    }

  NSMutableDictionary *app = [self _mutableApplicationWithName:appName];
  if (app == nil)
    {
      return;
    }

  NSMutableArray *instances = [app objectForKey:@"instances"];
  if (instances == nil)
    {
      return;
    }

  // Remove the instance entry with the same (host, appName, port) identity.
  NSUInteger i;
  for (i = 0; i < [instances count]; i++)
    {
      id stored = [instances objectAtIndex:i];
      if ([stored isKindOfClass:[NSDictionary class]] &&
          [self _instance:stored hasIdentity:instance])
        {
          [instances removeObjectAtIndex:i];
          [self dataHasChanged];
          return;
        }
    }
}

- (void)updateInstance:(NSDictionary *)instance
         inApplication:(NSString *)appName
{
  if (instance == nil || appName == nil)
    {
      return;
    }

  NSMutableDictionary *app = [self _mutableApplicationWithName:appName];
  if (app == nil)
    {
      return;
    }

  NSMutableArray *instances = [app objectForKey:@"instances"];
  if (instances == nil)
    {
      return;
    }

  // Replace the stored instance entry with the same (host, appName, port)
  // identity with the new one.
  NSUInteger i;
  for (i = 0; i < [instances count]; i++)
    {
      id stored = [instances objectAtIndex:i];
      if ([stored isKindOfClass:[NSDictionary class]] &&
          [self _instance:stored hasIdentity:instance])
        {
          [instances replaceObjectAtIndex:i withObject:instance];
          [self dataHasChanged];
          return;
        }
    }
}

- (void)replaceInstance:(NSDictionary *)oldInstance
           withInstance:(NSDictionary *)newInstance
          inApplication:(NSString *)appName
{
  if (oldInstance == nil || newInstance == nil || appName == nil)
    {
      return;
    }

  NSMutableDictionary *app = [self _mutableApplicationWithName:appName];
  if (app == nil)
    {
      return;
    }

  NSMutableArray *instances = [app objectForKey:@"instances"];
  if (instances == nil)
    {
      return;
    }

  // Locate the entry by the OLD identity and replace it. The new entry may
  // carry a different host, so the match must use the old entry, not the
  // new one (updateInstance:inApplication: matches on the new entry's
  // identity and would miss when the host changed).
  NSUInteger i;
  for (i = 0; i < [instances count]; i++)
    {
      id stored = [instances objectAtIndex:i];
      if ([stored isKindOfClass:[NSDictionary class]] &&
          [self _instance:stored hasIdentity:oldInstance])
        {
          [instances replaceObjectAtIndex:i withObject:newInstance];
          [self dataHasChanged];
          return;
        }
    }
}

//--------------------------------------------------------------------
// Instance identity helpers
// An instance is identified by the combination (host, appName, port),
// the same rule GSWTaskD uses on its side.

- (NSMutableDictionary *)_mutableApplicationWithName:(NSString *)appName
{
  if (appName == nil)
    {
      return nil;
    }

  NSUInteger i;
  for (i = 0; i < [_applicationArray count]; i++)
    {
      id app = [_applicationArray objectAtIndex:i];

      if ([app isKindOfClass:[NSDictionary class]] &&
          [[app objectForKey:@"name"] isEqual:appName])
        {
          return app;
        }
    }

  return nil;
}

- (BOOL)_instance:(NSDictionary *)instance hasIdentity:(NSDictionary *)other
{
  if (instance == nil || other == nil)
    {
      return NO;
    }

  // Identity is the combination (host, appName, port).
  if (![[instance objectForKey:@"host"] isEqual:[other objectForKey:@"host"]])
    {
      return NO;
    }
  if (![[instance objectForKey:@"appName"]
        isEqual:[other objectForKey:@"appName"]])
    {
      return NO;
    }

  // The port is compared as a number: entries may hold it as a string
  // or as a JSON number depending on where they came from.
  id port = [instance objectForKey:@"port"];
  id otherPort = [other objectForKey:@"port"];

  if (port == nil || otherPort == nil ||
      [port integerValue] != [otherPort integerValue])
    {
      return NO;
    }

  return YES;
}

- (void)addInstances:(NSInteger)number
              onHost:(id)host
      forApplication:(id)application
         inDirectory:(NSString *)base
{
  int i;

  for (i = 0; i < number; i++)
    {
      NSString *imageName = [base
        stringByAppendingPathComponent:[NSString
                                         stringWithFormat:@"App%d.mom", i]];

      if (imageName)
        {
          // For now, just create a placeholder
          // In a real implementation, this would copy the application bundle
        }
    }
}

//--------------------------------------------------------------------
// Configuration loading and saving

- (void)loadFromDisk
{
  NSString *path = [GSWMonitorConfig pathForSiteConfig];
  NSData   *jsonData = [NSData dataWithContentsOfFile:path];

  if (jsonData)
    {
      NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:jsonData
                                                           options:0
                                                             error:nil];
      if (dict)
        {
          [self setDictionary:dict];
        }
    }
}

- (BOOL)saveChanges
{
  return [self writeToPath:[GSWMonitorConfig pathForSiteConfig]];
}

+ (GSWMonitorConfig *)configWithContentsOfFile:(NSString *)path
{
  id config = nil;

  @try
    {
      NSData *jsonData = [NSData dataWithContentsOfFile:path];

      if (jsonData)
        {
          NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:jsonData
                                                               options:0
                                                                 error:nil];
          if (dict)
            {
              config = [[GSWMonitorConfig alloc] init];
              [config setDictionary:dict];
            }
        }
    }
  @catch (NSException *e)
    {
      [config autorelease];
      [NSException raise:NSInvalidArgumentException
                  format:@"Error loading config: %@", e];
    }

  return config;
}

- (BOOL)writeToPath:(NSString *)path
{
  // Build a dictionary for serialization holding both the site config and the
  // hosts.
  NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];

  // Add site config values
  NSString *smtphost = [self SMTPhost];
  if (smtphost)
    {
      [dict setObject:smtphost forKey:GSWMonitorConfigSMTPhostKey];
    }

  NSString *emailReturn = [self emailReturnAddr];
  if (emailReturn)
    {
      [dict setObject:emailReturn forKey:GSWMonitorConfigEmailReturnAddrKey];
    }

  NSNumber *passwordRequired =
    [NSNumber numberWithBool:[self isPasswordRequired]];
  [dict setObject:passwordRequired forKey:GSWMonitorConfigPasswordRequiredKey];

  // Add the hosts array
  [dict setObject:[_hostArray copy] forKey:GSWMonitorConfigHostsKey];

  // Add the applications array (each application dict nests its instance list)
  [dict setObject:[_applicationArray copy]
           forKey:GSWMonitorConfigApplicationsKey];

  // Add the users array (username, passwordHash, isAdmin per entry)
  [dict setObject:[_userArray copy] forKey:GSWMonitorConfigUsersKey];

  NSData *jsonData =
    [NSJSONSerialization dataWithJSONObject:dict
                                    options:NSJSONWritingPrettyPrinted
                                      error:nil];

  [dict release];

  return [jsonData writeToFile:path atomically:YES];
}

//--------------------------------------------------------------------
// Configuration retrieval

- (NSDictionary *)siteDictionary
{
  return _siteConfig;
}

- (void)setDictionary:(NSDictionary *)dict
{
  [_siteConfig removeAllObjects];

  // Set site config
  NSString *smtphost = [dict objectForKey:GSWMonitorConfigSMTPhostKey];
  if (smtphost)
    {
      [_siteConfig setObject:smtphost forKey:GSWMonitorConfigSMTPhostKey];
    }

  NSString *emailReturn =
    [dict objectForKey:GSWMonitorConfigEmailReturnAddrKey];
  if (emailReturn)
    {
      [_siteConfig setObject:emailReturn
                      forKey:GSWMonitorConfigEmailReturnAddrKey];
    }

  NSNumber *passwordRequired =
    [dict objectForKey:GSWMonitorConfigPasswordRequiredKey];
  if (passwordRequired)
    {
      [_siteConfig setObject:passwordRequired
                      forKey:GSWMonitorConfigPasswordRequiredKey];
    }

  // Read the hosts array
  [_hostArray removeAllObjects];
  NSArray *hosts = [dict objectForKey:GSWMonitorConfigHostsKey];
  if (hosts)
    {
      [_hostArray addObjectsFromArray:hosts];
    }

  // Read the applications array. NSJSONSerialization yields immutable
  // dictionaries and arrays, but the instance lists are modified in place
  // later (add/update/remove instance), so store mutable copies of each
  // application and its instance list.
  [_applicationArray removeAllObjects];
  NSArray *apps = [dict objectForKey:GSWMonitorConfigApplicationsKey];

  NSUInteger i;
  for (i = 0; i < [apps count]; i++)
    {
      id app = [apps objectAtIndex:i];

      if (![app isKindOfClass:[NSDictionary class]])
        {
          continue;
        }

      NSMutableDictionary *mutableApp = [app mutableCopy];
      NSArray             *instances = [mutableApp objectForKey:@"instances"];

      if (instances == nil)
        {
          [mutableApp setObject:[NSMutableArray array] forKey:@"instances"];
        }
      else
        {
          NSMutableArray *mutableInstances = [instances mutableCopy];
          [mutableApp setObject:mutableInstances forKey:@"instances"];
          [mutableInstances release];
        }

      [_applicationArray addObject:mutableApp];
      [mutableApp release];
    }

  // Read the users array. User dictionaries are only read (never mutated in
  // place), so the immutable dictionaries from JSON are stored as-is;
  // setPassword:forUser: replaces an entry with a mutable copy when needed.
  [_userArray removeAllObjects];
  NSArray *users = [dict objectForKey:GSWMonitorConfigUsersKey];
  if (users)
    {
      NSUInteger j;
      for (j = 0; j < [users count]; j++)
        {
          id user = [users objectAtIndex:j];

          if ([user isKindOfClass:[NSDictionary class]])
            {
              [_userArray addObject:user];
            }
        }
    }
}

- (id)applicationWithName:(NSString *)anApplication
{
  int i;

  for (i = 0; i < [_applicationArray count]; i++)
    {
      id app = [_applicationArray objectAtIndex:i];

      if ([app isKindOfClass:[NSDictionary class]] &&
          [[app objectForKey:@"name"] isEqual:anApplication])
        {
          return app;
        }
    }

  return nil;
}

- (id)hostWithName:(NSString *)aHost
{
  int i;

  for (i = 0; i < [_hostArray count]; i++)
    {
      id host = [_hostArray objectAtIndex:i];

      // Hosts are normally plain name strings; older configs may hold host
      // dictionaries with a "name" key. Accept either form.
      NSString *hostName = nil;
      if ([host isKindOfClass:[NSString class]])
        {
          hostName = host;
        }
      else if ([host isKindOfClass:[NSDictionary class]])
        {
          hostName = [host objectForKey:@"name"];
        }

      if (hostName && [hostName isEqual:aHost])
        {
          return host;
        }
    }

  return nil;
}

- (id)instanceWithName:(NSString *)anInstance
{
  int i;

  for (i = 0; i < [_instanceArray count]; i++)
    {
      id instance = [_instanceArray objectAtIndex:i];

      //| Check for non-null name on instance
      if ([instance name] && [[instance name] isEqual:anInstance])
        {
          return instance;
        }
    }

  return nil;
}

- (NSArray *)instancesWithHostName:(NSString *)host
{
  NSUInteger      i, j;
  NSMutableArray *result = [NSMutableArray array];

  // Go through hosts and applications to find the instances.
  for (i = 0; i < [_hostArray count]; i++)
    {
      id aHost = [_hostArray objectAtIndex:i];

      NSString *hostName = [self nameForHost:aHost];
      if (hostName && [hostName isEqual:host])
        {
          NSArray *apps = [self applicationsForHost:aHost];
          for (j = 0; j < [apps count]; j++)
            {
              id app = [apps objectAtIndex:j];

              [result addObjectsFromArray:[self instancesForApplication:app]];
            }
        }
    }

  return result;
}

- (id)instanceWithHostnameAndPort:(NSString *)hostName port:(NSString *)port
{
  int i;

  // The hostName must be the long form of the host name for it to be eligible
  // in the cache.
  for (i = 0; i < [_instanceArray count]; i++)
    {
      id instance = [_instanceArray objectAtIndex:i];

      id instanceHost = [self hostForInstance:instance];
      if (instanceHost && [instanceHost isEqual:[self hostWithName:hostName]])
        {
          NSString *instancePort = [self portForInstance:instance];
          if (instancePort && [instancePort isEqual:port])
            {
              return instance;
            }
        }
    }

  return nil;
}

+ (NSString *)pathForSiteConfig
{
  return [[GSWMonitorConfig configDirectoryPath]
    stringByAppendingPathComponent:@"site.json"];
}

+ (NSString *)pathForAdaptorConfig
{
  return [[GSWMonitorConfig configDirectoryPath]
    stringByAppendingPathComponent:@"adaptor.json"];
}

//--------------------------------------------------------------------
// Remote configuration retrieval

+ (GSWMonitorConfig *)getSiteConfigFromHostAndPort:(NSString *)configHostName
                                              port:(int)aPort
                                           timeout:(NSTimeInterval)timeout
                                             error:(NSString **)error
{
  // TODO: implement REST API call to wotaskd/gswtaskd
  // For now, return an empty config
  if (error)
    {
      *error = @"Remote configuration retrieval not yet implemented";
    }

  return nil;
}

//--------------------------------------------------------------------
// Configuration file paths

+ (NSString *)configDirectoryPath
{
  NSString *path = [[[NSProcessInfo processInfo] environment]
    objectForKey:@"GSWEB_CONFIG_DIR"];

  if (!path)
    {
      // NSArray *paths =
      // NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,
      // NSUserDomainMask, YES); path = [[paths objectAtIndex:0]
      // stringByAppendingPathComponent:@"GSWeb"];
      path = @"/tmp";
    }

  return path;
}

//--------------------------------------------------------------------
// Host, application, and instance accessors

- (NSString *)nameForHost:(id)host
{
  if ([host isKindOfClass:[NSDictionary class]])
    {
      return [host objectForKey:@"name"];
    }
  if ([host isKindOfClass:[NSString class]])
    {
      return host;
    }
  return nil;
}

- (NSArray *)applicationsForHost:(id)host
{
  if ([host isKindOfClass:[NSDictionary class]])
    {
      return [host objectForKey:@"applications"];
    }
  return [NSArray array];
}

- (NSArray *)instancesForApplication:(id)application
{
  if ([application isKindOfClass:[NSDictionary class]])
    {
      NSArray *instances = [application objectForKey:@"instances"];
      return instances ? instances : [NSArray array];
    }
  return [NSArray array];
}

- (id)hostForInstance:(id)instance
{
  if ([instance isKindOfClass:[NSDictionary class]])
    {
      return [instance objectForKey:@"host"];
    }
  return nil;
}

- (NSString *)portForInstance:(id)instance
{
  if ([instance isKindOfClass:[NSDictionary class]])
    {
      return [instance objectForKey:@"port"];
    }
  return nil;
}

@end
