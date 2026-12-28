/** GSWMonitorConfig.h - <title>GSWMonitor: Configuration Class</title>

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

#import <Foundation/Foundation.h>

// Dictionary keys for site configuration
extern NSString *const GSWMonitorConfigSMTPhostKey;
extern NSString *const GSWMonitorConfigEmailReturnAddrKey;
extern NSString *const GSWMonitorConfigPasswordRequiredKey;
extern NSString *const GSWMonitorConfigHostsKey;
extern NSString *const GSWMonitorConfigApplicationsKey;
extern NSString *const GSWMonitorConfigUsersKey;

/**
 * GSWMonitorConfig is a lightweight configuration manager for GSWeb monitoring.
 * It maintains the in-memory state of monitored hosts, applications, and
 * instances, and provides JSON serialization for REST API communication with
 * wotaskd/gswtaskd.
 */
@interface GSWMonitorConfig : NSObject
{
  NSMutableDictionary *_siteConfig;
  NSMutableArray      *_hostArray;
  NSMutableArray      *_applicationArray;
  NSMutableArray      *_instanceArray;
  NSMutableArray      *_userArray;
  id                   _localHost;
  BOOL                 _hasChanges;
  NSMutableDictionary *_globalErrorDictionary;
}

//--------------------------------------------------------------------
// Singleton instance

/** Return the shared configuration instance */
+ (GSWMonitorConfig *)sharedConfig;

//--------------------------------------------------------------------
// Site-level configuration

/** SMTP host for email notifications */
@property (nonatomic, copy) NSString *SMTPhost;

/** Return address for email notifications */
@property (nonatomic, copy) NSString *emailReturnAddr;

/** Whether password authentication is required */
@property (nonatomic, assign) BOOL isPasswordRequired;

//--------------------------------------------------------------------
// Users (authentication)

/** Array of user dictionaries; each has the keys username, passwordHash and
    isAdmin. The password hash is never the plaintext password. */
@property (nonatomic, readonly) NSArray *users;

/** Whether any users are configured. Login is required once the first user
    exists; before that the application is open and unauthenticated. */
- (BOOL)hasUsers;

/** Return the user dictionary with the given username, or nil */
- (id)userWithName:(NSString *)username;

/** Whether the named user exists and carries the admin flag */
- (BOOL)isAdmin:(NSString *)username;

/** Validate a username/password pair against the stored password hashes */
- (BOOL)validateUser:(NSString *)username password:(NSString *)password;

/** Add a user with a hashed password. Returns NO if the username is already
    taken or the password cannot be hashed. */
- (BOOL)addUserWithName:(NSString *)username
               password:(NSString *)password
                isAdmin:(BOOL)isAdmin;

/** Replace the password of the named user. Returns NO if the user does not
    exist or the password cannot be hashed. */
- (BOOL)setPassword:(NSString *)password forUser:(NSString *)username;

/** Set the admin flag of the named user. Returns NO if the user does not
    exist. */
- (BOOL)setAdminFlag:(BOOL)isAdmin forUser:(NSString *)username;

/** Remove the named user. Returns NO if the user does not exist. */
- (BOOL)removeUserWithName:(NSString *)username;

//--------------------------------------------------------------------
// Object graph accessors

/** Array of monitored hosts */
@property (nonatomic, readonly) NSArray *hostArray;

/** Array of monitored applications */
@property (nonatomic, readonly) NSArray *applicationArray;

/** Array of monitored instances */
@property (nonatomic, readonly) NSArray *instanceArray;

/** Reference to the local host */
@property (nonatomic, readonly) id localHost;

//--------------------------------------------------------------------
// Change notifications

/** Returns whether the configuration has been modified */
@property (nonatomic, readonly) BOOL hasChanges;

/** Resets the change flag */
- (void)resetChanges;

/** Marks the configuration as changed */
- (void)dataHasChanged;

//--------------------------------------------------------------------
// Error collection

/** Global error dictionary for collecting errors */
@property (nonatomic, readonly) NSDictionary *globalErrorDictionary;

//--------------------------------------------------------------------
// Adding and deleting hosts

/** Add a host to the configuration */
- (void)addHost:(id)host;

/** Remove a host from the configuration */
- (void)removeHost:(id)host;

/** Return the canonical identity key for a host string, used for deduplication.
    Resolves the host to its IP address when possible; otherwise falls back to
   the lowercased literal string. */
- (NSString *)canonicalHostKey:(NSString *)host;

//--------------------------------------------------------------------
// Adding and deleting applications

/** Add an application to the configuration */
- (void)addApplication:(id)application;

/** Remove an application from the configuration */
- (void)removeApplication:(id)application;

/** Create an application entry with the given name and add it to the
    configuration (no-op if an application with that name already exists) */
- (void)addApplicationWithName:(NSString *)name;

/** Remove the application with the given name, together with all of its
    instance entries */
- (void)removeApplicationWithName:(NSString *)name;

/** Return the application list sorted by name (case-insensitive, ascending) */
- (NSArray *)applicationsSortedByName;

//--------------------------------------------------------------------
// Adding and deleting instances

/** Add an instance to the configuration */
- (void)addInstance:(id)instance;

/** Remove an instance from the configuration */
- (void)removeInstance:(id)instance;

/** Add an instance entry to the named application */
- (void)addInstance:(NSDictionary *)instance toApplication:(NSString *)appName;

/** Remove an instance entry from the named application */
- (void)removeInstance:(NSDictionary *)instance
       fromApplication:(NSString *)appName;

/** Replace the stored instance entry with the same (host, appName, port)
    identity with the given one */
- (void)updateInstance:(NSDictionary *)instance
         inApplication:(NSString *)appName;

/** Replace the stored instance entry identified by <oldInstance> with
    <newInstance>. Unlike updateInstance:inApplication: the replacement is
    located by the OLD entry's identity, so the new entry may carry a
    different host (e.g. the discovery sync correcting a stale bind host). */
- (void)replaceInstance:(NSDictionary *)oldInstance
           withInstance:(NSDictionary *)newInstance
          inApplication:(NSString *)appName;

/** Add multiple instances for an application on a host */
- (void)addInstances:(NSInteger)number
              onHost:(id)host
      forApplication:(id)application
         inDirectory:(NSString *)base;

//--------------------------------------------------------------------
// Configuration loading and saving

/** Load configuration from the default on-disk location */
- (void)loadFromDisk;

/** Save the current configuration (site config + hosts) to the default location
 */
- (BOOL)saveChanges;

/** Load configuration from a JSON file */
+ (GSWMonitorConfig *)configWithContentsOfFile:(NSString *)path;

/** Save configuration to a JSON file */
- (BOOL)writeToPath:(NSString *)path;

//--------------------------------------------------------------------
// Configuration retrieval

/** Get site configuration dictionary */
- (NSDictionary *)siteDictionary;

/** Get application named 'anApplication' */
- (id)applicationWithName:(NSString *)anApplication;

/** Get host named 'aHost' */
- (id)hostWithName:(NSString *)aHost;

/** Get instance named 'anInstance' */
- (id)instanceWithName:(NSString *)anInstance;

/** Get instances for a given host */
- (NSArray *)instancesWithHostName:(NSString *)host;

/** Get instance with hostname and port */
- (id)instanceWithHostnameAndPort:(NSString *)hostName port:(NSString *)port;

//--------------------------------------------------------------------
// Remote configuration retrieval

/** Fetch configuration from a remote wotaskd/gswtaskd instance */
+ (GSWMonitorConfig *)getSiteConfigFromHostAndPort:(NSString *)configHostName
                                              port:(int)aPort
                                           timeout:(NSTimeInterval)timeout
                                             error:(NSString **)error;

//--------------------------------------------------------------------
// Configuration file paths

/** Return the default configuration directory path */
+ (NSString *)configDirectoryPath;

/** Return the path for site config file */
+ (NSString *)pathForSiteConfig;

/** Return the path for adaptor config file */
+ (NSString *)pathForAdaptorConfig;

//--------------------------------------------------------------------
// Host, application, and instance accessors
// These methods provide access to the properties of the objects in the
// configuration

/** Get the name of a host */
- (NSString *)nameForHost:(id)host;

/** Get the applications for a host */
- (NSArray *)applicationsForHost:(id)host;

/** Get the instances for an application */
- (NSArray *)instancesForApplication:(id)application;

/** Get the host for an instance */
- (id)hostForInstance:(id)instance;

/** Get the port for an instance */
- (NSString *)portForInstance:(id)instance;

@end