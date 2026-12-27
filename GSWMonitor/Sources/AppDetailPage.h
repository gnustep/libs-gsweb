/** AppDetailPage.h - <title>GSWMonitor: App Detail Page Component</title>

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

#import <WebObjects/WebObjects.h>
#import "SecurePage.h"

/**
 * AppDetailPage shows the instance table for a single application, with
 * per-instance controls, a group-controls row, statistics, and an
 * add-instance box.
 *
 * The page reads the configured instance list from GSWMonitorConfig and the
 * live state (state, statistics) from GSWMonitorController's per-host cache,
 * and merges the two into the row list it renders. Selection is kept on the
 * page (an array of instance identity keys) and reconstructed from the form on
 * every request, since GSWeb components are recreated per request.
 */
@interface AppDetailPage : SecurePage
{
  NSDictionary   *currentApplication;
  NSMutableArray *instances;
  NSDictionary   *currentInstance;
  NSString       *currentHost;
  NSMutableArray *selectedInstanceKeys;
  NSString       *instanceNameFilterValue;
  NSString       *filterErrorMessage;
  NSString       *portToAdd;
  NSString       *selectedHost;
  NSString       *errorMessage;
  NSString       *noticeMessage;
  BOOL            showDetailStatistics;
}

//--------------------------------------------------------------------
// Current application

/**
 * Get the application whose details are displayed
 */
- (NSDictionary *)currentApplication;

/**
 * Set the application whose details are displayed
 */
- (void)setCurrentApplication:(NSDictionary *)value;

//--------------------------------------------------------------------
// Instance list (the merged row list)

/**
 * Get the list of instance rows for the current application. Each row is the
 * configured instance merged with its live state from the controller's
 * per-host cache. This is the list bound to the WORepetition.
 */
- (NSArray *)instances;

/**
 * Set the list of instance rows (the repetition's list binding)
 */
- (void)setInstances:(NSArray *)value;

/**
 * Get the current instance (the repetition's item, a merged row dictionary)
 */
- (NSDictionary *)currentInstance;

/**
 * Set the current instance (the repetition's item)
 */
- (void)setCurrentInstance:(NSDictionary *)value;

//--------------------------------------------------------------------
// Selection

/**
 * Get the selected instance identity keys
 */
- (NSMutableArray *)selectedInstanceKeys;

/**
 * Set the selected instance identity keys
 */
- (void)setSelectedInstanceKeys:(NSMutableArray *)value;

/**
 * Returns whether the instance with the given identity key is selected
 */
- (BOOL)isSelectedInstance;

/**
 * Set the selection state of the current instance (WOCheckBox pushback)
 */
- (void)setIsSelectedInstance:(BOOL)value;

//--------------------------------------------------------------------
// Group selection

/**
 * Action: select all instances
 */
- (WOComponent *)selectAllAction;

/**
 * Action: deselect all instances
 */
- (WOComponent *)selectNoneAction;

/**
 * Action: select the running instances
 */
- (WOComponent *)selectRunning;

/**
 * Action: select the not-running instances
 */
- (WOComponent *)selectNotRunning;

/**
 * Action: select the instances whose name matches the filter
 */
- (WOComponent *)selectInstanceNamesMatchingFilter;

/**
 * Get/set the instance name filter value
 */
- (NSString *)instanceNameFilterValue;
- (void)setInstanceNameFilterValue:(NSString *)value;

/**
 * Get the filter error message (if any)
 */
- (NSString *)filterErrorMessage;

/**
 * Set the filter error message
 */
- (void)setFilterErrorMessage:(NSString *)value;

//--------------------------------------------------------------------
// Statistics toggle

/**
 * Get/set whether the statistics columns are shown
 */
- (BOOL)showDetailStatistics;
- (void)setShowDetailStatistics:(BOOL)value;

/**
 * Action: toggle the statistics columns
 */
- (id)showStatisticsClicked;

//--------------------------------------------------------------------
// Per-instance actions

/**
 * Action: start the current instance
 */
- (id)startInstance;

/**
 * Action: stop the current instance
 */
- (id)stopInstance;

/**
 * Action: toggle auto-recover for the current instance
 */
- (id)toggleAutoRecover;

/**
 * Action: toggle refuse-new-sessions for the current instance
 */
- (id)toggleRefuseNewSessions;

/**
 * Action: toggle scheduling for the current instance
 */
- (id)toggleScheduling;

/**
 * Action: delete the current instance from the configuration
 */
- (id)deleteInstance;

/**
 * Action: open the configuration page for the current instance
 */
- (id)configureInstance;

//--------------------------------------------------------------------
// Group actions

/**
 * Action: start all selected instances
 */
- (id)startAllClicked;

/**
 * Action: stop all selected instances
 */
- (id)stopAllClicked;

/**
 * Action: enable auto-recover for all selected instances
 */
- (id)autoRecoverEnableAllClicked;

/**
 * Action: disable auto-recover for all selected instances
 */
- (id)autoRecoverDisableAllClicked;

/**
 * Action: accept new sessions for all selected instances
 */
- (id)acceptNewSessionsAllClicked;

/**
 * Action: refuse new sessions for all selected instances
 */
- (id)refuseNewSessionsAllClicked;

/**
 * Action: enable scheduling for all selected instances
 */
- (id)schedulingEnableAllClicked;

/**
 * Action: disable scheduling for all selected instances
 */
- (id)schedulingDisableAllClicked;

/**
 * Action: clear the death count for all selected instances
 */
- (id)clearAllDeathsClicked;

/**
 * Action: delete all selected instances from the configuration
 */
- (id)deleteAllInstancesClicked;

//--------------------------------------------------------------------
// Add instance

/**
 * Get/set the port number for the new instance
 */
- (NSString *)portToAdd;
- (void)setPortToAdd:(NSString *)value;

/**
 * Get/set the host on which to add the instances
 */
- (NSString *)selectedHost;
- (void)setSelectedHost:(NSString *)value;

/**
 * Action: add the specified number of instances on the selected host
 */
- (id)addInstanceClicked;

/**
 * Returns whether there is at least one host to add instances on
 */
- (BOOL)hasHosts;

//--------------------------------------------------------------------
// Display helpers

/**
 * Returns the display name of the current instance
 */
- (NSString *)instanceDisplayName;

/**
 * Returns the "host:port" string of the current instance
 */
- (NSString *)instanceHostPort;

/**
 * Returns the live state of the current instance
 */
- (NSString *)instanceState;

/**
 * Returns the path to the status image for the current instance
 */
- (NSString *)instanceStatusImage;

/**
 * Returns the text description of the current instance's status
 */
- (NSString *)instanceStatusImageText;

/**
 * Returns whether the current instance is running
 */
- (BOOL)instanceIsRunning:(id)instance;

/**
 * Returns the auto-recover setting label of the current instance
 */
- (NSString *)autoRecoverLabel;

/**
 * Returns the refuse-new-sessions setting label of the current instance
 */
- (NSString *)refuseNewSessionsLabel;

/**
 * Returns the scheduling setting label of the current instance
 */
- (NSString *)schedulingLabel;

/**
 * Returns the next scheduled shutdown string of the current instance
 */
- (NSString *)nextShutdown;

/**
 * Returns whether there is at least one instance to display
 */
- (BOOL)hasInstances;

/**
 * Returns whether auto-refresh is enabled
 */
- (BOOL)isRefreshEnabled;

//--------------------------------------------------------------------
// Per-instance statistics
//
// These read the statistics sub-dictionary of the current instance (the row
// being rendered by the repetition) and return the display string for the
// corresponding statistics column.

/**
 * Returns the number of transactions for the current instance
 */
- (NSString *)transactionsForCurrentInstance;

/**
 * Returns the number of active sessions for the current instance
 */
- (NSString *)activeSessionsForCurrentInstance;

/**
 * Returns the average transaction time for the current instance
 */
- (NSString *)averageTransactionTimeForCurrentInstance;

/**
 * Returns the average idle time for the current instance
 */
- (NSString *)averageIdleTimeForCurrentInstance;

//--------------------------------------------------------------------
// Statistics totals

/**
 * Returns the total number of transactions across the displayed instances
 */
- (NSString *)totalTransactions;

/**
 * Returns the total number of active sessions across the displayed instances
 */
- (NSString *)totalActiveSessions;

/**
 * Returns the average transaction time across the displayed instances
 */
- (NSString *)totalAverageTransaction;

/**
 * Returns the average idle time across the displayed instances
 */
- (NSString *)totalAverageIdleTime;

/**
 * Returns the transaction rate per minute across the displayed instances
 */
- (NSString *)actualRatePerMinute;

/**
 * Returns the total transactions for the active instances
 */
- (NSString *)totalTransactionsForActiveInstances;

/**
 * Returns the active sessions for the active instances
 */
- (NSString *)activeSessionsForActiveInstances;

//--------------------------------------------------------------------
// Navigation and refresh

/**
 * Action: open the hosts page
 */
- (id)hostsPageClicked;

/**
 * Action: refresh the page
 */
- (id)refreshClicked;

/**
 * Returns the site's view refresh rate (seconds) as a string
 */
- (NSString *)refreshRate;

/**
 * Returns the JavaScript auto-refresh reload code
 */
- (NSString *)refreshScript;

//--------------------------------------------------------------------
// Error and notice messages

/**
 * Get the error message to display (if any)
 */
- (NSString *)errorMessage;
- (void)setErrorMessage:(NSString *)value;

/**
 * Get the notice message to display (if any)
 */
- (NSString *)noticeMessage;
- (void)setNoticeMessage:(NSString *)value;

/**
 * Returns YES if there is an error message to display
 */
- (BOOL)hasError;

/**
 * Returns YES if there is a notice message to display
 */
- (BOOL)hasNotice;

@end
