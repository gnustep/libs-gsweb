/** GSWMonitorAuth.h - <title>GSWMonitor: Password Hashing Helper</title>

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

/**
 * GSWMonitorAuth provides password hashing and verification for the monitor.
 *
 * Passwords are never stored in plaintext. A password is salted and stretched
 * with iterated SHA-1 (a PBKDF1-style construction) using the portable
 * NSData (SHA1) category from the WebObjects framework, whose backend is
 * selected by configure across libmd (FreeBSD), GnuTLS/OpenSSL (Linux) and
 * CommonCrypto (macOS). The stored hash is a self-describing string:
 *
 *     gswmonitor$<iterations>$<salt-hex>$<digest-hex>
 *
 * Because the iteration count and salt are embedded in the stored value, the
 * scheme can be strengthened later without invalidating existing hashes.
 */
@interface GSWMonitorAuth : NSObject
{}

/**
 * Hash a password and return the stored hash string, or nil if the password
 * is nil or hashing fails. Each call uses a fresh random salt, so hashing the
 * same password twice yields different strings.
 */
+ (NSString *)hashPassword:(NSString *)password;

/**
 * Return YES if <password> matches the stored hash string <hashString>.
 * Returns NO for a nil/empty password, a nil/malformed hash string, or a
 * mismatch.
 */
+ (BOOL)verifyPassword:(NSString *)password againstHash:(NSString *)hashString;

@end