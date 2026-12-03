# GNUmakefile - Tests/gsweb/WebSocketFrameCodec: GNUmakefile
#
#  Unit tests for the GSWWebSocketFrameCodec class
#  (frame encode/decode round-trips, masking, ping/pong/close handling,
#   Sec-WebSocket-Accept key derivation).
#
#  Copyright (C) 2026 Free Software Foundation, Inc.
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

include $(GNUSTEP_MAKEFILES)/Auxiliary/gsweb_wo.make

ADDITIONAL_INCLUDE_DIRS+=-I$(GNUSTEP_MAKEFILES)/TestFramework

ifneq ($(FOUNDATION_LIB),gnu)
ADDITIONAL_TOOL_LIBS = -framework WebObjects -framework WOExtensions
else
ADDITIONAL_TOOL_LIBS = -lWebObjects -lWOExtensions
endif

TOOL_NAME = general
general_OBJC_FILES = general.m

include $(GNUSTEP_MAKEFILES)/tool.make
