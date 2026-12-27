/** main.m - <title>GSWTaskD: Main entry point</title>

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
#import "GSWTaskdApplication.h"
#import "GSWLocalMonitor.h"

int
main(int argc, const char *argv[])
{
  ENTER_POOL

  GSWTaskdApplication *app = AUTORELEASE([[GSWTaskdApplication alloc] init]);

  // Parse command-line arguments
  int       statisticsInterval = 60; // Default 60 seconds
  NSString *logDirectory = nil;
  NSString *monitorHost  = nil;

  int i = 1;
  while (i < argc)
    {
      NSString *arg = [NSString stringWithUTF8String:argv[i]];

      if ([arg isEqualToString:@"--statistics-interval"] && i + 1 < argc)
        {
          i++;
          statisticsInterval =
            [[NSString stringWithUTF8String:argv[i]] intValue];
        }
      else if ([arg isEqualToString:@"--logdir"] && i + 1 < argc)
        {
          i++;
          logDirectory = [NSString stringWithUTF8String:argv[i]];
        }
      else if ([arg isEqualToString:@"--monitor-host"] && i + 1 < argc)
        {
          i++;
          monitorHost = [NSString stringWithUTF8String:argv[i]];
        }
      i++;
    }

  // Fall back to the WOMonitorHost environment variable (wotaskd convention)
  // when no --monitor-host flag was given.
  if (monitorHost == nil)
    {
      monitorHost = [[NSProcessInfo processInfo] environment][@"WOMonitorHost"];
    }

  // Configure the monitor
  GSWLocalMonitor *monitor = [app monitor];
  [monitor setStatisticsInterval:statisticsInterval];

  if (logDirectory)
    {
      [monitor setLogDirectory:logDirectory];
    }

  if (monitorHost != nil && [monitorHost length] > 0)
    {
      [app setMonitorHost:monitorHost];
    }

  [app start];

  // Keep the main thread running with a run loop
  [[NSRunLoop currentRunLoop] run];

  LEAVE_POOL
  return 0;
}