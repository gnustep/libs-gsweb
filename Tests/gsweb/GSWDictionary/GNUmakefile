# GNUmakefile - Tests/gsweb/GSWDictionary: GNUmakefile
#
#  Unit tests for the GSWDictionary class.
#
#  Copyright (C) 2025 Free Software Foundation, Inc.
#
#  This file is part of the GNUstep Web Library.
#
#   This library is free software; you can redistribute it and/or
#   modify it under the terms of the GNU Library General Public
#   License as published by the Free Software Foundation; either
#   version 2 of the License, or (at your option) any later version.
#
#   This library is distributed in the hope that it will be useful,
#   but WITHOUT ANY WARRANTY; without even the implied warranty of
#   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
#   Library General Public License for more details.
#
#   You should have received a copy of the GNU Library General Public
#   License along with this library; if not, write to the Free
#   Software Foundation, Inc., 675 Mass Ave, Cambridge, MA 02139, USA.

include $(GNUSTEP_MAKEFILES)/common.make

include ../../../gsweb_wo.make

ADDITIONAL_INCLUDE_DIRS+=-I$(GNUSTEP_MAKEFILES)/TestFramework

TOOL_NAME = general
general_OBJC_FILES = general.m
# NB: for tools the libraries must go into ADDITIONAL_TOOL_LIBS; the
# per-tool general_LIBS variable is only honored for libraries and would
# be silently ignored here.
ADDITIONAL_TOOL_LIBS += $(AUXILIARY_GSW_LIBS)

include $(GNUSTEP_MAKEFILES)/tool.make
