/** GSWTaskdWOMPHandler.m - <title>GSWTaskD: Class GSWTaskdWOMPHandler</title>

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

#import "GSWTaskdWOMPHandler.h"
#import "GSWLocalMonitor.h"
#import "HTTPStatusCodes.h"

@implementation GSWTaskdWOMPHandler

- (void)handleWOMPRequest:(NSString *)path
{
  [self
    logMessage:[NSString stringWithFormat:@"Handling WOMP request: %@", path]];

  // Path format: /gswtaskd.gswa/<command>/<parameters>
  // Example:
  // /gswtaskd.gswa/lb/applicationName=DynamicElements&applicationHost=localhost&applicationPort=8081&message=lifebeat
  // We need to skip the first two components: /gswtaskd.gswa/ and <command>/

  // Skip the leading /
  if ([path length] == 0 || [path characterAtIndex:0] != '/')
    {
      [self sendError:HTTP_BAD_REQUEST
              message:@"Invalid WOMP request: path must start with /"];
      return;
    }

  NSString *remaining = [path substringFromIndex:1];

  // Skip the base path component (gswtaskd.gswa)
  NSRange baseSlash = [remaining rangeOfString:@"/"];
  if (baseSlash.location == NSNotFound)
    {
      [self sendError:HTTP_BAD_REQUEST
              message:@"Invalid WOMP request: no command found"];
      return;
    }

  remaining = [remaining substringFromIndex:baseSlash.location + 1];

  // Now extract the command
  NSRange commandSlash = [remaining rangeOfString:@"/"];

  NSString *command;
  NSString *parameterString;

  if (commandSlash.location != NSNotFound)
    {
      // There's a / after the command, so extract it
      command = [remaining substringToIndex:commandSlash.location];
      parameterString =
        [remaining substringFromIndex:commandSlash.location + 1];
    }
  else
    {
      // No parameters, the whole remaining is the command
      command = remaining;
      parameterString = @"";
    }

  [self logMessage:[NSString stringWithFormat:@"Command: '%@'", command]];
  [self logMessage:[NSString stringWithFormat:@"Parameter string: '%@'",
                                              parameterString]];

  // Parse parameters
  [self parseQueryString:parameterString];

  if (!command || [command length] == 0)
    {
      [self sendError:HTTP_BAD_REQUEST message:@"Missing command in path"];
      return;
    }

  // Handle different WOMP commands.
  //
  // The GSWeb lifebeat thread (GSWLifebeatThread.m) sends every
  // lifebeat-family message to the "lb" path and distinguishes them with a
  // "message" query parameter (hasStarted, lifebeat, willStop, willCrash).
  // The "hs"/"ws"/"wc" path commands are kept as a fallback for clients that
  // use them, but the real GSWeb clients rely on the "message" parameter, so
  // it must be honored here or every message would be treated as a plain
  // lifebeat (state "running") and hasStarted/willStop/willCrash would be
  // lost.
  if ([command isEqualToString:@"hs"])
    {
      [self handleHasStartedCommand];
    }
  else if ([command isEqualToString:@"lb"])
    {
      NSString *message = [_params objectForKey:@"message"];

      if ([message isEqualToString:@"hasStarted"])
        {
          [self handleHasStartedCommand];
        }
      else if ([message isEqualToString:@"willStop"])
        {
          [self handleWillStopCommand];
        }
      else if ([message isEqualToString:@"willCrash"])
        {
          [self handleWillCrashCommand];
        }
      else
        {
          // "lifebeat" (or no message parameter): a plain lifebeat
          [self handleLifebeatCommand];
        }
    }
  else if ([command isEqualToString:@"ws"])
    {
      [self handleWillStopCommand];
    }
  else if ([command isEqualToString:@"wc"])
    {
      [self handleWillCrashCommand];
    }
  else
    {
      [self
        sendError:HTTP_BAD_REQUEST
          message:[NSString stringWithFormat:@"Unknown command: %@", command]];
    }
}

- (NSString *)appNameFromParams
{
  NSString *appName = [_params objectForKey:@"applicationName"];
  [self
    logMessage:[NSString stringWithFormat:@"appNameFromParams: returning '%@'",
                                          appName]];
  return appName;
}

- (NSString *)appHostFromParams
{
  return [_params objectForKey:@"applicationHost"];
}

- (NSString *)appPortFromParams
{
  return [_params objectForKey:@"applicationPort"];
}

- (void)handleHasStartedCommand
{
  NSString *appHost = [self appHostFromParams];
  NSString *appPort = [self appPortFromParams];
  NSString *appName = [self appNameFromParams];

  [self logMessage:[NSString stringWithFormat:@"Instance has started - %@:%@",
                                              appHost, appPort]];

  // Update instance tracking - this will create the instance if it doesn't
  // exist
  [_monitor updateInstance:appName host:appHost port:appPort state:@"started"];

  NSString *responseBody = @"GSWTaskD: Instance started\r\n";
  [self sendResponse:responseBody];
}

- (void)handleLifebeatCommand
{
  NSString *appHost = [self appHostFromParams];
  NSString *appPort = [self appPortFromParams];
  NSString *appName = [self appNameFromParams];

  [self logMessage:[NSString stringWithFormat:@"Lifebeat from %@:%@", appHost,
                                              appPort]];
  [self logMessage:[NSString
                     stringWithFormat:
                       @"Lifebeat parameters: appName='%@' host='%@' port='%@'",
                       appName, appHost, appPort]];

  // Update instance tracking - this will create the instance if it doesn't
  // exist
  [_monitor updateInstance:appName host:appHost port:appPort state:@"running"];

  NSString *responseBody = @"GSWTaskD: Lifebeat received\r\n";
  [self sendResponse:responseBody];
}

- (void)handleWillStopCommand
{
  NSString *appHost = [self appHostFromParams];
  NSString *appPort = [self appPortFromParams];
  NSString *appName = [self appNameFromParams];

  [self logMessage:[NSString stringWithFormat:@"Instance will stop - %@:%@",
                                              appHost, appPort]];

  // Update instance tracking
  [_monitor updateInstance:appName host:appHost port:appPort state:@"stopping"];

  NSString *responseBody = @"GSWTaskD: Instance will stop\r\n";
  [self sendResponse:responseBody];
}

- (void)handleWillCrashCommand
{
  NSString *appHost = [self appHostFromParams];
  NSString *appPort = [self appPortFromParams];
  NSString *appName = [self appNameFromParams];

  [self logMessage:[NSString stringWithFormat:@"Instance will crash - %@:%@",
                                              appHost, appPort]];

  // Update instance tracking
  [_monitor updateInstance:appName host:appHost port:appPort state:@"crashing"];

  NSString *responseBody = @"GSWTaskD: Instance will crash\r\n";
  [self sendResponse:responseBody];
}

@end