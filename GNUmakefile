#  Main Makefile for GNUstep Web
#  
#  Copyright (C) 1999-2000 Free Software Foundation, Inc.
#
#  Written by:	Manuel Guesdon <mguesdon@sbuilders.com>
#
#  This file is part of GNUstep Web
#
#   This file is part of the GNUstep Web Library.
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

ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
  ifeq ($(GNUSTEP_MAKEFILES),)
    $(warning )
    $(warning Unable to obtain GNUSTEP_MAKEFILES setting from gnustep-config!)
    $(warning Perhaps gnustep-make is not properly installed,)
    $(warning so gnustep-config is not in your PATH.)
    $(warning )
    $(warning Your PATH is currently $(PATH))
    $(warning )
  endif
endif

ifeq ($(GNUSTEP_MAKEFILES),)
  $(error You need to set GNUSTEP_MAKEFILES before compiling!)
endif

include $(GNUSTEP_MAKEFILES)/common.make

include ./Version
include ./config.mak

#
# The list of subproject directories
#
# The top-level build only builds the libraries. The tests are downstream
# consumers that link against the installed libraries, so they are not part
# of the default build; see the 'tests' target below.
#
ifeq ($(GDL2),yes)
SUBPROJECTS = GSWeb \
	GSWExtensions \
	GSWDatabase
else
SUBPROJECTS = GSWeb \
        GSWExtensions
endif

#	GSWExtensionsGSW \
#GSWAdaptors

-include Makefile.preamble

include $(GNUSTEP_MAKEFILES)/aggregate.make

#
# Directories that 'make clean' should also clean, on top of SUBPROJECTS
# (which aggregate.make already recurses into for the clean target).
#
# The default build stays limited to the libraries above, but cleaning is
# exhaustive: everything that can be built in-tree is cleaned, including
# the on-demand tests, the examples, the monitoring tools, the Apache
# adaptor and the documentation.  Directories without a makefile (e.g. an
# unconfigured adaptor) are skipped, so this is safe on a fresh checkout.
#
CLEAN_SUBPROJECTS = \
	GSWExtensionsGSW \
	GSWAdaptors/Apache2 \
	GSWMonitor/Sources \
	GSWTaskD/Sources \
	Examples/hello \
	Examples/WebBookStore1 \
	Testing/DynamicElements \
	Tests \
	Doc

.PHONY: clean-subprojects
internal-clean::
	@for dir in $(CLEAN_SUBPROJECTS); do \
	  if [ -f $$dir/$(MAKEFILE_NAME) ]; then \
	    echo "Making clean in $$dir ..."; \
	    abs_build_dir="$(ABS_GNUSTEP_BUILD_DIR)"; \
	    if [ "$${abs_build_dir}" = "." ]; then \
	      gsbuild="."; \
	    else \
	      gsbuild="$${abs_build_dir}/$$dir"; \
	    fi; \
	    if $(MAKE) -C $$dir -f $(MAKEFILE_NAME) \
	              $(GNUSTEP_MAKE_NO_PRINT_DIRECTORY_FLAG) --no-keep-going \
	              clean GNUSTEP_BUILD_DIR="$$gsbuild" _GNUSTEP_MAKE_PARALLEL=no; then \
	      :; else exit $$?; \
	    fi; \
	  fi; \
	done

#
# Build the unit tests. The tests link against the installed libraries
# (-lWebObjects, -lWOExtensions), so 'make install' must be run first:
#
#   1. make          (build the libraries)
#   2. make install  (install the libraries)
#   3. make tests    (build the tests)
#
# (On FreeBSD use gmake instead of make.)
#
# To run the tests afterwards, execute the test binaries directly, e.g.
#   Tests/gsweb/GSWDictionary/obj/general
# or run the whole suite with the GNUstep testsuite runner:
#   gnustep-tests Tests
#
.PHONY: tests
tests:
	$(MAKE) -C Tests

-include Makefile.postamble

