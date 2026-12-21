/** NSData+Compress.m - <title>GSWeb: NSData / zlib</title>

   Copyright (C) 2003 Free Software Foundation, Inc.

   Written by:	Manuel Guesdon
   Date:     May 2003
   Updated by David Wetzel <dave@turbocat.de>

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

#include "config.h"

#include "GSWeb.h"
#ifdef HAVE_LIBZ
#include <zlib.h>

void
GZPutLong(void *ptr, uLong value)
{
  int n;
  for (n = 0; n < 4; n++)
    {
      ((unsigned char *) ptr)[n] = (value & 0xff);
      value >>= 8;
    }
};

@implementation NSData (GSWZLib)

- (NSData *)deflate
{
  z_stream       zs;
  NSUInteger     selfLength = [self length];
  const void    *inBytes = [self bytes];
  NSMutableData *out;
  unsigned char *p;
  uLong          bound;
  uLong          clen;
  uLong          crc;
  int            err;

  if (selfLength > UINT_MAX)
    {
      return nil; // z_stream uses 32-bit counts
    }

  memset(&zs, 0, sizeof(zs));
  err = deflateInit2(&zs, 4, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY);
  if (err != Z_OK)
    {
      return nil;
    }

  bound = deflateBound(&zs, (uLong) selfLength);
  out = [NSMutableData dataWithLength:10 + bound + 8];
  p = [out mutableBytes];

  // gzip header
  p[0] = 0x1f;
  p[1] = 0x8b;
  p[2] = Z_DEFLATED;
  p[3] = 0;                      // flags
  p[4] = p[5] = p[6] = p[7] = 0; // mtime
  p[8] = 0;                      // XFL
  p[9] = 3;                      // OS = Unix

  zs.next_in = (Bytef *) inBytes;
  zs.avail_in = (uInt) selfLength;
  zs.next_out = p + 10;
  zs.avail_out = (uInt) bound;

  err = deflate(&zs, Z_FINISH);
  clen = zs.total_out;
  deflateEnd(&zs);
  if (err != Z_STREAM_END)
    {
      return nil;
    }

  crc = crc32(0L, Z_NULL, 0);
  if (selfLength > 0)
    {
      crc = crc32(crc, inBytes, (uInt) selfLength);
    }
  GZPutLong(p + 10 + clen, crc);
  GZPutLong(p + 14 + clen, (uLong) selfLength);
  [out setLength:10 + clen + 8];
  return out;
}

@end

#endif
