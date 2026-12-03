# configure.in for GSWeb library
# Process this file with autoconf to produce a configure script.
#
#   Copyright (C) 1993,1994, 1995, 1996, 1997 Free Software Foundation, Inc.
#
#   Written by: Mirko Viviani <mirko.viviani@rccr.cremona.it>
#
#   This file is part of the GSWeb library.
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
#   Software Foundation, Inc., 59 Temple Place, Suite 330, Boston, MA 02111 USA
builtin(include, config/pathxml.m4)dnl

AC_INIT

if test -z "$GNUSTEP_MAKEFILES"; then
  AC_MSG_ERROR([You must run set GNUSTEP_MAKEFILES or run the GNUstep initialization script first!])
fi

AC_CONFIG_HEADERS([config.h GSWeb/config.h])

#--------------------------------------------------------------------
# Define default gswnames
#--------------------------------------------------------------------
AC_ARG_WITH(gswnames,
 [  --with-gswnames=NAMESPC Set the default namespace (gsw,wo,all=def)])
AC_MSG_CHECKING(default gswnames)
if test "x$with_gswnames" = "x"; then
  GSWNAMES=all
else
  GSWNAMES=${with_gswnames}
fi
AC_MSG_RESULT($GSWNAMES)
AC_SUBST(GSWNAMES)

#--------------------------------------------------------------------
# Check for GDL2
#--------------------------------------------------------------------
AC_CHECK_FILE($GNUSTEP_MAKEFILES/Auxiliary/gdl2.make, GDL2=yes, GDL2=no)
if test "$GDL2" = yes; then
  AC_DEFINE(HAVE_GDL2)
else
  AC_MSG_WARN(Could not find GNUstep Database Library 2. Will assume a compatible library exists anyway.)
fi
AC_SUBST(GDL2)

#--------------------------------------------------------------------
# Check for zlib
# AC_CHECL_LIB sets HAVE_LIBZ instead of HAVE_ZLIB
#--------------------------------------------------------------------
AC_CHECK_HEADERS(zlib.h)
if test $ac_cv_header_zlib_h = yes; then
  AC_CHECK_LIB(z, gzseek)
fi

#--------------------------------------------------------------------
# Check for libwrap
#--------------------------------------------------------------------
saved_LIBS="$LIBS"
WRAP_LIBS=""
AC_CHECK_LIB(wrap, main, wrap_ok=yes, wrap_ok=no)
if test "$wrap_ok" = yes; then
  LIBS="-lwrap"
  echo -n "checking whether libnsl is needed... "
  AC_TRY_LINK([#include <tcpd.h>
	       int allow_severity, deny_severity;],
	      [struct request_info *request; hosts_access(request);],
	need_nsl=no, need_nsl=yes)
  echo $need_nsl
  if test "$need_nsl" = yes; then
    LIBS="$LIBS -lnsl";
    echo -n "checking whether -lwrap and -lnsl work... "
    AC_TRY_LINK([#include <tcpd.h>
	         int allow_severity, deny_severity;],
	        [struct request_info *request; hosts_access(request);],
	need_nsl=yes,need_nsl=error)
    if test "$need_nsl" = error; then
      echo -n " libwrap seems unusable even with libnsl! :"
      wrap_ok=no
    fi
    echo $need_nsl
  fi

  if test "$wrap_ok" = yes; then
    WRAP_LIBS="$LIBS"
    HAVE_LIBWRAP=1
    AC_DEFINE(HAVE_LIBWRAP)
  fi
fi
AC_SUBST(LIBWRAP,$wrap_ok)
LIBS="$saved_LIBS $WRAP_LIBS"

#--------------------------------------------------------------------
# Check recent libxml for XML parser
#--------------------------------------------------------------------

# Save CFLAGS and LIBS as AM_PATH_XML clobbers these variables regardless
# of the success of the macro.
saved_LIBS="$LIBS"
saved_CFLAGS="$CFLAGS"

AM_PATH_XML(2.3.0, enable_libxml=yes, enable_libxml=no)
if test $enable_libxml = yes; then
  CPPFLAGS="$CPPFLAGS $XML_CFLAGS"
  AUX_INCS="$AUX_INCS $XML_CFLAGS"
  LIBS="$LIBS $XML_LIBS"
  HAVE_LIBXML=1
  AC_DEFINE(HAVE_LIBXML,1,
           [Define if libxml available])
else
  HAVE_LIBXML=0
  # Restore the CFLAGS and LIBS because AM_PATH_XML messes them
  LIBS="$saved_LIBS"
  CFLAGS="$saved_CFLAGS"
fi

#--------------------------------------------------------------------
# Find additional image libs
#--------------------------------------------------------------------
AC_ARG_ENABLE(png,
  [  --disable-png           Disable PNG support],,
  enable_png=yes)

if test $enable_png = yes; then

  PNG_CPPFLAGS="`pkg-config --cflags libpng`"
  CPPFLAGS="$CPPFLAGS $PNG_CPPFLAGS"
  AUX_INCS="$AUX_INCS $PNG_CPPFLAGS"
  AC_CHECK_HEADER(png.h, [], [], [])

  AC_CHECK_LIB(png, png_sig_cmp)
fi

#--------------------------------------------------------------------
# Check for a SHA-1 implementation (NSData+SHA1, used by the WebSocket
# handshake to compute Sec-WebSocket-Accept).  Neither Apple Foundation
# nor gnustep-base expose digests, so we must find one ourselves.
# See TLS.md for the per-platform table.
#
# We probe instead of branching on $host_os: this tree does not call
# AC_CANONICAL_HOST, so host_os is empty unless --host was given, and
# uname-sniffing would still be brittle for cross builds.  Exactly ONE
# SHA1_BACKEND_* macro is defined here, in priority order; NSData+SHA1.m
# switches purely on those macros, so configure's choice and the compiled
# backend can never disagree (e.g. a FreeBSD build forced onto OpenSSL).
#
# Priority: libmd (FreeBSD base) > GnuTLS (what gnustep-base already uses
# for TLS) > OpenSSL EVP > BSD libc <sha1.h> (OpenBSD/NetBSD) > CommonCrypto
# (Darwin).  Each branch appends its -l flag to LIBS explicitly in the
# action-if-found (see the NOTE below), so it flows into AUX_LIBS and thence
# to both the framework and every app target.  The matching SHA1_BACKEND_*
# macro is declared in config.h.in, otherwise AC_DEFINE lands only in
# confdefs.h and never reaches the compiled config.h.
#--------------------------------------------------------------------
have_sha1=no

# NOTE: AC_CHECK_LIB prepends its -l flag to LIBS only for the duration of the
# link test and then RESTORES LIBS to what it was (ac_check_lib_save_LIBS).  It
# does NOT leave the flag in place.  So each success action must append the
# library explicitly, or the framework/apps never link it.

# 1. FreeBSD base system ships libmd (SHA1_Init/Update/Final in <sha.h>).
AC_CHECK_LIB(md, SHA1_Init,
  [have_sha1=yes
   LIBS="$LIBS -lmd"
   AC_DEFINE(SHA1_BACKEND_LIBMD, 1,
     [Define to use FreeBSD libmd (<sha.h>) for SHA-1.])],
  [have_sha1=no])

# 2. GnuTLS: natural on Linux/GNU since gnustep-base depends on it for TLS.
if test "$have_sha1" = no; then
  AC_CHECK_LIB(gnutls, gnutls_hash_fast,
    [have_sha1=yes
     LIBS="$LIBS -lgnutls"
     AC_DEFINE(SHA1_BACKEND_GNUTLS, 1,
       [Define to use GnuTLS gnutls_hash_fast() for SHA-1.])
     GNUTLS_CPPFLAGS="`pkg-config --cflags gnutls 2>/dev/null`"
     if test -n "$GNUTLS_CPPFLAGS"; then
       AUX_INCS="$AUX_INCS $GNUTLS_CPPFLAGS"
     fi],
    [have_sha1=no])
fi

# 3. OpenSSL/libresolv's libcrypto via the EVP interface.
if test "$have_sha1" = no; then
  AC_CHECK_LIB(crypto, EVP_Digest,
    [have_sha1=yes
     LIBS="$LIBS -lcrypto"
     AC_DEFINE(SHA1_BACKEND_OPENSSL, 1,
       [Define to use OpenSSL's EVP interface for SHA-1.])
     OPENSSL_CPPFLAGS="`pkg-config --cflags openssl 2>/dev/null`"
     if test -n "$OPENSSL_CPPFLAGS"; then
       AUX_INCS="$AUX_INCS $OPENSSL_CPPFLAGS"
     fi],
    [have_sha1=no])
fi

# 4. OpenBSD/NetBSD: SHA1Init lives in libc, reachable with no extra flag.
#    We test the SYMBOL (AC_CHECK_FUNC), not the header: on many systems a
#    stray <sha1.h> exists under /usr/local/include from unrelated ports
#    (apr_sha1.h, asterisk, nettle), so an AC_CHECK_HEADER could succeed
#    while pointing at a foreign API.  AC_CHECK_FUNC links against libc only
#    (no -l), which is precisely "is this in the base C library".  This branch
#    is therefore dead on FreeBSD (libmd/<sha.h> won at step 1) and harmless
#    elsewhere.  The pre-existing AC_TRY_LINK uses at lines 76/84 are left
#    untouched to keep this change scoped to the WebSocket work.
if test "$have_sha1" = no; then
  AC_CHECK_FUNC(SHA1Init,
    [have_sha1=yes
     AC_DEFINE(SHA1_BACKEND_BSDLIBC, 1,
       [Define to use BSD libc (<sha1.h>) for SHA-1.])],
    [have_sha1=no])
fi

# 5. macOS/Darwin: CommonCrypto is part of the system; no library or header
#    probe applies (there is no <sha1.h>), so recognise the platform by uname
#    and let the C code include <CommonCrypto/CommonDigest.h>.
if test "$have_sha1" = no; then
  case "`uname -s 2>/dev/null`" in
    Darwin)
      have_sha1=yes
      AC_DEFINE(SHA1_BACKEND_COMMONCRYPTO, 1,
        [Define to use Apple CommonCrypto CC_SHA1 for SHA-1.])
      AC_MSG_CHECKING([for SHA-1 (CommonCrypto, built in)])
      AC_MSG_RESULT([yes])
      ;;
  esac
fi

if test "$have_sha1" = no; then
  AC_MSG_WARN([No SHA-1 backend found (tried libmd, GnuTLS, OpenSSL, libc,
    CommonCrypto).  The WebSocket handshake will not link.  On Debian/Ubuntu
    install libgnutls-dev or libssl-dev; on Fedora, gnutls-devel or
    openssl-devel; libmd is part of the FreeBSD base system.])
fi

#--------------------------------------------------------------------
# Record the version
#--------------------------------------------------------------------
AC_MSG_CHECKING(for the version of GSWeb we are compiling)
if test -f "Version"; then
  . ./Version
fi
AC_MSG_RESULT($VERSION)
AC_SUBST(VERSION)
AC_SUBST(MAJOR_VERSION)
AC_SUBST(MINOR_VERSION)
AC_SUBST(SUBMINOR_VERSION)
AC_SUBST(GCC_VERSION)

AUX_LIBS="$LIBS"
AC_SUBST(AUX_INCS)
AC_SUBST(AUX_LIBS)

#--------------------------------------------------------------------
# Write the Makefiles
#--------------------------------------------------------------------
AC_CONFIG_FILES([config.mak gsweb.make GSWeb/Makefile.preamble])
AC_OUTPUT
