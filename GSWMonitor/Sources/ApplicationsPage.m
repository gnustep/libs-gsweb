/** ApplicationsPage.m - <title>GSWMonitor: Applications Page Component</title>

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

#import "ApplicationsPage.h"
#import "GSWMonitorConfig.h"
#import "GSWMonitorController.h"

@implementation ApplicationsPage

//--------------------------------------------------------------------
// Accessors for the applications list

- (NSArray *)applications
{
  // The application list is managed by the configuration singleton.
  // The repetition item is the application dictionary, so the template
  // bindings use key paths (currentApplication.name) to read its fields.
  return [[GSWMonitorConfig sharedConfig] applicationsSortedByName];
}

- (void)setApplications:(NSArray *)value
{
  // The applications list is managed by the configuration singleton.
  // This setter exists only to satisfy the WORepetition binding.
  ASSIGN(applications, value);
}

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
// Accessors for the new application name

- (NSString *)newApplicationName
{
  return newApplicationName;
}

- (void)setNewApplicationName:(NSString *)value
{
  ASSIGN(newApplicationName, value);
}

//--------------------------------------------------------------------
// Running and configured instance counts

- (BOOL)isRunningForCurrentApplication
{
  NSString *name = [currentApplication objectForKey:@"name"];
  return [[GSWMonitorController sharedController] isApplicationRunning:name];
}

- (NSString *)runningInstancesCountForCurrentApplication
{
  NSString  *name = [currentApplication objectForKey:@"name"];
  NSUInteger count = [[GSWMonitorController sharedController]
    runningInstanceCountForApplication:name];
  return [NSString stringWithFormat:@"%lu", (unsigned long) count];
}

- (NSString *)configuredInstancesCountForCurrentApplication
{
  NSString         *name = [currentApplication objectForKey:@"name"];
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  id                app = [config applicationWithName:name];
  NSUInteger        count = [[config instancesForApplication:app] count];
  return [NSString stringWithFormat:@"%lu", (unsigned long) count];
}

- (NSString *)totalInstancesRunning
{
  NSUInteger total = 0;
  NSArray   *apps = [self applications];

  NSUInteger i;
  for (i = 0; i < [apps count]; i++)
    {
      id        app = [apps objectAtIndex:i];
      NSString *name = [app objectForKey:@"name"];
      if (name)
        {
          total += [[GSWMonitorController sharedController]
            runningInstanceCountForApplication:name];
        }
    }

  return [NSString stringWithFormat:@"%lu", (unsigned long) total];
}

- (NSString *)totalInstancesConfigured
{
  NSUInteger        total = 0;
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  NSArray          *apps = [config applicationArray];

  NSUInteger i;
  for (i = 0; i < [apps count]; i++)
    {
      id app = [apps objectAtIndex:i];
      total += [[config instancesForApplication:app] count];
    }

  return [NSString stringWithFormat:@"%lu", (unsigned long) total];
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

- (id)addApplication
{
  WORequest *request = [[self context] request];
  NSString  *name = [request formValueForKey:@"newApplicationName"];

  if (name == nil || [name length] == 0)
    {
      [self setErrorMessage:@"Please enter an application name."];
      return self;
    }

  // Check for duplicates
  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  if ([config applicationWithName:name] != nil)
    {
      [self setErrorMessage:
              [NSString
                stringWithFormat:@"\"%@\" is already in the application list.",
                                 name]];
      return self;
    }

  // Add the application to the configuration and save
  [config addApplicationWithName:name];
  [config saveChanges];

  [self
    setNoticeMessage:
      [NSString
        stringWithFormat:@"\"%@\" was added to the application list.", name]];
  [self setNewApplicationName:@""];
  return self;
}

- (id)deleteApplication
{
  NSString *name = [currentApplication objectForKey:@"name"];

  if (name == nil || [name length] == 0)
    {
      [self setErrorMessage:@"No application was specified for removal."];
      return self;
    }

  GSWMonitorConfig *config = [GSWMonitorConfig sharedConfig];
  if ([config applicationWithName:name] != nil)
    {
      [config removeApplicationWithName:name];
      [config saveChanges];

      [self
        setNoticeMessage:
          [NSString
            stringWithFormat:@"\"%@\" was removed from the application list.",
                             name]];
    }
  else
    {
      [self
        setErrorMessage:
          [NSString
            stringWithFormat:@"\"%@\" was not found in the application list.",
                             name]];
    }

  return self;
}

- (id)appDetails
{
  id detailPage = [self pageWithName:@"AppDetailPage"];
  NSLog(@"setCurrentApplication: %@", currentApplication);
  [detailPage setCurrentApplication:currentApplication];
  return detailPage;
}

- (id)configureApplication
{
  id configurePage = [self pageWithName:@"ConfigurePage"];
  [configurePage setCurrentApplication:currentApplication];
  return configurePage;
}

//--------------------------------------------------------------------
// Memory management

- (void)dealloc
{
  RELEASE(applications);
  RELEASE(currentApplication);
  RELEASE(newApplicationName);
  RELEASE(errorMessage);
  RELEASE(noticeMessage);
  [super dealloc];
}

@end
