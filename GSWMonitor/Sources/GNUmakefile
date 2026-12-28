#
#  GSWMonitor makefile for the GNUstepWeb
#
#  Copyright (C) 2026 Free Software Foundation, Inc.
#
#  Written by:	David Wetzel <dave@turbocat.de>
#
#  This file is part of GNUstepWeb
#
#  This library is free software; you can redistribute it and/or
#  modify it under the terms of the GNU Library General Public
#  License as published by the Free Software Foundation; either
#  version 2 of the License, or (at your option) any later version.
#
#  This library is distributed in the hope that it will be useful,
#  but WITHOUT ANY WARRANTY; without even the implied warranty of
#  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.	 See the GNU
#  Library General Public License for more details.
#
#  You should have received a copy of the GNU Library General Public
#  License along with this library; if not, write to the Free
#  Software Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.
#

include $(GNUSTEP_MAKEFILES)/common.make
include $(GNUSTEP_MAKEFILES)/Auxiliary/gsweb.make

GSWAPP_NAME=GSWMonitor
GSWMonitor_HAS_GSWCOMPONENTS=YES
GSWMonitor_PRINCIPAL_CLASS=GSWMonitorApplication

# The bundle resource files and directories
GSWMonitor_RESOURCE_FILES = \
Resources/Info-GSWMonitor.plist \

GSWMonitor_WEBSERVER_RESOURCE_FILES = \
	gswmonitor.css \
	status-running.svg \
	status-stopped.svg

# The Objective-C source files to be compiled
GSWMonitor_OBJC_FILES = \
GSWMonitor_main.m \
GSWMonitorApplication.m \
GSWMonitorAuth.m \
GSWMonitorConfig.m \
GSWMonitorController.m \
Session.m \
GSWMonitorComponent.m \
SecurePage.m \
DirectAction.m \
LoginPage.m \
Main.m \
ApplicationsPage.m \
NavigationPage.m \
HostsPage.m \
AppDetailPage.m \
ConfigurePage.m \
HelpPage.m \
PreferencesPage.m \
UsersPage.m \

GSWMonitor_COMPONENTS = \
Components/Main.wo \
Components/LoginPage.wo \
Components/NavigationPage.wo \
Components/HostsPage.wo \
Components/ApplicationsPage.wo \
Components/AppDetailPage.wo \
Components/ConfigurePage.wo \
Components/HelpPage.wo \
Components/PreferencesPage.wo \
Components/UsersPage.wo \

-include Makefile.preamble

include $(GNUSTEP_MAKEFILES)/gswapp.make

ifneq ($(FOUNDATION_LIB),gnu)
AUXILIARY_GSW_LIBS = -framework WebObjects -framework WOExtensions
else
AUXILIARY_GSW_LIBS += -lWebObjects -lWOExtensions
endif

-include Makefile.postamble

# Custom clean target to remove core files
clean::
	rm -f ./*.core