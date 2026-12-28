/** GSWMonitorAuth.m - <title>GSWMonitor: Password Hashing Helper</title>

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

#import "GSWMonitorAuth.h"
#import <WebObjects/NSData+SHA1.h>

// Key-stretching iteration count. 4096 rounds of SHA-1 is a reasonable
// balance between brute-force resistance and login latency. The value is
// stored alongside each hash, so it can be raised later without invalidating
// existing passwords.
static const NSUInteger GSWMonitorAuthIterations = 4096;

// Salt length in bytes.
static const NSUInteger GSWMonitorAuthSaltLength = 16;

// Prefix identifying our hash format, so a stored value can be recognised.
static NSString *const GSWMonitorAuthPrefix = @"gswmonitor";

//--------------------------------------------------------------------
// Encode <data> as a string of lowercase hexadecimal characters.
static NSString *
GSWMonitorAuthHexData(NSData *data)
{
  const unsigned char *bytes = [data bytes];
  NSUInteger           length = [data length];
  NSMutableString     *hex = [NSMutableString stringWithCapacity:length * 2];
  NSUInteger           i;

  for (i = 0; i < length; i++)
    {
      [hex appendFormat:@"%02x", bytes[i]];
    }

  return hex;
}

//--------------------------------------------------------------------
// Decode a string of hexadecimal characters into <out>. Returns YES on
// success, NO if the string has an odd length or contains a non-hex
// character.
static BOOL
GSWMonitorAuthDecodeHex(NSString *hex, NSMutableData *out)
{
  NSUInteger length = [hex length];

  if ((length % 2) != 0)
    {
      return NO;
    }

  [out setLength:0];
  NSUInteger i;
  for (i = 0; i < length; i += 2)
    {
      NSString    *pair = [hex substringWithRange:NSMakeRange(i, 2)];
      NSScanner   *scanner = [NSScanner scannerWithString:pair];
      unsigned int value = 0;

      if (![scanner scanHexInt:&value])
        {
          return NO;
        }

      uint8_t byte = (uint8_t) value;
      [out appendBytes:&byte length:1];
    }

  return YES;
}

//--------------------------------------------------------------------
// Return <length> cryptographically-strong random bytes. arc4random() is
// already used by the WebObjects framework (GSWWebSocketFrameCodec), so it is
// available on every platform this builds on.
static NSData *
GSWMonitorAuthRandomData(NSUInteger length)
{
  NSMutableData *data = [NSMutableData dataWithLength:length];
  uint8_t       *bytes = [data mutableBytes];
  NSUInteger     i;

  for (i = 0; i < length; i++)
    {
      bytes[i] = (uint8_t) (arc4random() % 256);
    }

  return data;
}

@implementation GSWMonitorAuth

+ (NSString *)hashPassword:(NSString *)password
{
  if (password == nil)
    {
      return nil;
    }

  NSData *salt = GSWMonitorAuthRandomData(GSWMonitorAuthSaltLength);
  if (salt == nil)
    {
      return nil;
    }

  // Seed the digest with salt || password, then stretch it with repeated
  // SHA-1 over the previous digest (PBKDF1-style).
  NSMutableData *digest = [NSMutableData data];
  [digest appendData:salt];
  [digest appendData:[password dataUsingEncoding:NSUTF8StringEncoding]];

  NSData    *hashed = [digest sha1Digest];
  NSUInteger i;
  for (i = 1; i < GSWMonitorAuthIterations; i++)
    {
      hashed = [hashed sha1Digest];
      if (hashed == nil)
        {
          return nil;
        }
    }

  if (hashed == nil)
    {
      return nil;
    }

  return [NSString stringWithFormat:@"%@$%lu$%@$%@", GSWMonitorAuthPrefix,
                                    (unsigned long) GSWMonitorAuthIterations,
                                    GSWMonitorAuthHexData(salt),
                                    GSWMonitorAuthHexData(hashed)];
}

+ (BOOL)verifyPassword:(NSString *)password againstHash:(NSString *)hashString
{
  if (password == nil || hashString == nil)
    {
      return NO;
    }

  NSArray *components = [hashString componentsSeparatedByString:@"$"];

  // Expected layout: gswmonitor $ iterations $ salt-hex $ digest-hex
  if ([components count] != 4)
    {
      return NO;
    }

  if (![[components objectAtIndex:0] isEqualToString:GSWMonitorAuthPrefix])
    {
      return NO;
    }

  NSUInteger iterations
    = (NSUInteger)[(NSString *) [components objectAtIndex:1] longLongValue];
  if (iterations == 0)
    {
      return NO;
    }

  NSMutableData *saltData = [NSMutableData data];
  NSMutableData *expected = [NSMutableData data];

  if (!GSWMonitorAuthDecodeHex([components objectAtIndex:2], saltData)
      || !GSWMonitorAuthDecodeHex([components objectAtIndex:3], expected))
    {
      return NO;
    }

  // Recompute the digest with the stored salt and iteration count.
  NSMutableData *digest = [NSMutableData data];
  [digest appendData:saltData];
  [digest appendData:[password dataUsingEncoding:NSUTF8StringEncoding]];

  NSData    *hashed = [digest sha1Digest];
  NSUInteger i;
  for (i = 1; i < iterations; i++)
    {
      hashed = [hashed sha1Digest];
      if (hashed == nil)
        {
          return NO;
        }
    }

  if (hashed == nil || [hashed length] != [expected length])
    {
      return NO;
    }

  // Constant-time comparison of the two digests.
  const unsigned char *a = [hashed bytes];
  const unsigned char *b = [expected bytes];
  NSUInteger           n = [hashed length];
  unsigned char        diff = 0;
  for (i = 0; i < n; i++)
    {
      diff |= (unsigned char) (a[i] ^ b[i]);
    }

  return diff == 0;
}

@end