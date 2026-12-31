/** GSWMonitorController.h - <title>GSWMonitor: REST Controller Class</title>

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

/**
 * GSWMonitorController handles REST communication with GSWTaskD daemons.
 *
 * It keeps a per-host cache of status information (availability and the
 * instance list reported by each host's GSWTaskD), refreshed on a schedule
 * by an NSTimer, so pages read the cache and never block on a REST call
 * during render.
 */
@interface GSWMonitorController : NSObject
{
  NSMutableDictionary *_hostStatus;
  NSTimer             *_refreshTimer;
  NSMutableDictionary *_apache2Status;
}

//--------------------------------------------------------------------
// Singleton instance

/**
 * Return the shared controller instance
 */
+ (GSWMonitorController *)sharedController;

//--------------------------------------------------------------------
// Scheduled refresh

/**
 * Start the scheduled host refresh timer
 */
- (void)startScheduledRefresh;

/**
 * Stop the scheduled host refresh timer
 */
- (void)stopScheduledRefresh;

//--------------------------------------------------------------------
// Host list

/**
 * Get all hosts
 */
- (NSArray *)allHosts;

/**
 * Check if a host is available (answered a REST call)
 */
- (BOOL)isHostAvailable:(NSString *)host;

/**
 * Get the cached status for a host:
 * {@"available": NSNumber(bool), @"instances": NSArray, @"timestamp": NSDate}
 */
- (NSDictionary *)statusForHost:(NSString *)host;

/**
 * Query a host directly and update its cache entry
 */
- (void)refreshHost:(NSString *)host;

/**
 * Drop a host's cache entry
 */
- (void)forgetHost:(NSString *)host;

//--------------------------------------------------------------------
// Instance access

/**
 * Get available instances for a host
 */
- (NSArray *)availableInstancesForHost:(NSString *)host;

/**
 * Get running instances for a host
 */
- (NSArray *)runningInstancesForHost:(NSString *)host;

/**
 * Get the total number of instances a host knows about
 */
- (NSUInteger)instanceCountForHost:(NSString *)host;

//--------------------------------------------------------------------
// Apache2 adaptor status

/**
 * Query the Apache2 adaptor's status endpoint for the instance numbers of
 * all apps it publishes. Returns a dictionary mapping app names to instance
 * numbers (NSNumber), or nil if the query fails.
 *
 * The Apache2 module serves JSON at /wo/status?format=json with the format:
 * {"showApps": true, "apps": [{"name": "MyApp", "instance": 1, ...}, ...]}
 *
 * The result is cached for GSWMonitorControllerRefreshInterval seconds, so
 * repeated calls during a page render do not re-query the adaptor.
 */
- (NSDictionary *)apache2InstanceNumbersOnHost:(NSString *)host port:(int)port;

//--------------------------------------------------------------------
// Instance management
//
// These issue the corresponding REST command to the host's GSWTaskD
// (/launch, /terminate, /restart, /kill) and read the instance's state
// and statistics from its /details. An instance is identified by the
// combination (host, appName, port), the same rule on both the monitor
// and taskd sides.

/**
 * Start an instance on a host (POST /launch/<app>/<host>/<port>)
 */
- (BOOL)startInstance:(NSString *)appName
                 port:(NSString *)port
               onHost:(NSString *)host;

/**
 * Stop an instance on a host (POST /terminate/<app>/<host>/<port>).
 *
 * The stop is graceful: the taskd asks the application to terminate itself
 * through its GSWeb admin endpoint; the app drains its sessions and reports
 * willStop on the way out. The instance stays registered as "not running".
 */
- (BOOL)stopInstance:(NSString *)appName
                port:(NSString *)port
              onHost:(NSString *)host;

/**
 * Restart an instance on a host (POST /restart/<app>/<host>/<port>)
 */
- (BOOL)restartInstance:(NSString *)appName
                   port:(NSString *)port
                 onHost:(NSString *)host;

/**
 * Kill an instance on a host (POST /kill/<app>/<host>/<port>)
 */
- (BOOL)killInstance:(NSString *)appName
                port:(NSString *)port
              onHost:(NSString *)host;

//--------------------------------------------------------------------
// Graceful session control (via GSWTaskD)
//
// These issue the corresponding REST command to the host's GSWTaskD
// (/refuse, /accept). The taskd forwards the command to the application's
// GSWeb admin endpoint
//   http://<bindHost>:<appPort>/womp/instanceRequest?command=<cmd>
// (see GSWAdminAction in GSWeb), so the monitor never talks to the
// application directly. The commands are graceful: "refuse" makes the app
// stop creating new sessions (existing sessions drain), "accept" lets it
// take new sessions again. They work for instances that registered through
// a lifebeat and that taskd did not launch itself.

/**
 * Ask the instance to refuse new sessions
 * (POST /refuse/<app>/<host>/<port> on the host's GSWTaskD)
 */
- (BOOL)refuseNewSessionsForInstance:(NSString *)appName
                                port:(NSString *)port
                              onHost:(NSString *)host;

/**
 * Ask the instance to accept new sessions again
 * (POST /accept/<app>/<host>/<port> on the host's GSWTaskD)
 */
- (BOOL)acceptNewSessionsForInstance:(NSString *)appName
                                port:(NSString *)port
                              onHost:(NSString *)host;

/**
 * Update the cached "refuseNewSessions" flag of the instance matching
 * (appName, port) in the per-host cache of every configured taskd.
 *
 * The cache is normally refreshed from the taskd's /list on a timer
 * (GSWMonitorControllerRefreshInterval). Calling this right after a
 * refuse/accept command makes the table column reflect the new state
 * immediately, instead of waiting for the next refresh. The next /list
 * poll re-confirms the value from the taskd.
 */
- (void)updateCachedRefuseNewSessions:(BOOL)refuse
                              appName:(NSString *)appName
                                 port:(NSString *)port;

/**
 * Get the instance's state as reported by GSWTaskD (GET
 * /details/<app>/<host>/<port>). Returns the "state" key from the details, or
 * "not running" if the instance could not be found.
 */
- (NSString *)instanceStatus:(NSString *)appName
                        port:(NSString *)port
                      onHost:(NSString *)host;

/**
 * Get the instance's statistics dictionary as reported by GSWTaskD
 * (GET /details/<app>/<host>/<port>). Returns the "statistics" key, or an
 * empty dictionary if the instance could not be found.
 */
- (NSDictionary *)instanceStatistics:(NSString *)appName
                                port:(NSString *)port
                              onHost:(NSString *)host;

//--------------------------------------------------------------------
// Application access

/**
 * Get all application names
 */
- (NSArray *)allApplications;

/**
 * Get all instances for an application
 */
- (NSArray *)allInstancesForApplication:(NSString *)appName;

/**
 * Find the live instance matching (appName, port) in the per-host cache of
 * every configured taskd, or nil if no taskd reports it.
 *
 * The instance's bind host is not the taskd's REST address (the taskd only
 * listens on localhost), so the live state is found by searching all taskd
 * hosts rather than querying the bind host.
 */
- (NSDictionary *)liveInstanceForAppName:(NSString *)appName
                                    port:(NSString *)port;

/**
 * Get the number of running instances of an application, across all hosts
 * (instances whose live state is "running" in the per-host cache)
 */
- (NSUInteger)runningInstanceCountForApplication:(NSString *)appName;

/**
 * Get the total number of running instances the monitor knows about,
 * computed directly from the per-host caches across all configured hosts
 * and deduped by instance identity. Independent of the configured
 * application list.
 */
- (NSUInteger)runningInstanceCount;

/**
 * Returns YES if any instance of the application is running, per the
 * controller's per-host cache
 */
- (BOOL)isApplicationRunning:(NSString *)appName;

//--------------------------------------------------------------------
// Discovery sync

/**
 * Sync the instances discovered on a host into the configuration:
 * discovered instances are added with autoStart off, existing entries are
 * updated with their live fields, and user settings (autoStart, args) are
 * never clobbered. The sync is additive only; it never removes entries.
 */
- (void)syncDiscoveredInstancesForHost:(NSString *)host;

@end