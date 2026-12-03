/** NSData+SHA1.h - Portable SHA-1 for GSWeb

    Copyright (C) 2026 Free Software Foundation, Inc.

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
**/

#ifndef _NSData_SHA1_h__
#define _NSData_SHA1_h__

#import <Foundation/Foundation.h>

/*
 * Portable SHA-1 category. Backends: CommonCrypto (Apple), BSD libc
 * (<sha1.h> on OpenBSD/NetBSD), libmd (<sha.h> on FreeBSD), GnuTLS
 * (Linux, default), or OpenSSL (define USE_OPENSSL to select).
 * See TLS.md for per-platform link flags.
 */
@interface NSData (SHA1)

/** Returns the 20-byte SHA-1 digest of the receiver, or nil on failure. */
-(NSData*)sha1Digest;

/** Returns the digest as 40 lowercase hex characters, or nil on failure. */
-(NSString*)sha1HexString;

@end

#endif /* _NSData_SHA1_h__ */
