/** NSData+SHA1.m - Portable SHA-1 for GSWeb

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

#include "config.h"
#import "NSData+SHA1.h"

/* Backend selection is driven entirely by configure (see configure.ac and
   TLS.md): exactly one SHA1_BACKEND_* macro is defined there, chosen by
   probing libmd > GnuTLS > OpenSSL EVP > BSD libc <sha1.h> > CommonCrypto.
   Do not add platform #elif tests here — they can disagree with what
   configure actually linked against (e.g. FreeBSD forced onto OpenSSL). */

#if !defined(SHA1_BACKEND_LIBMD) \
 && !defined(SHA1_BACKEND_GNUTLS) \
 && !defined(SHA1_BACKEND_OPENSSL) \
 && !defined(SHA1_BACKEND_BSDLIBC) \
 && !defined(SHA1_BACKEND_COMMONCRYPTO)
#  error "No SHA-1 backend selected: re-run configure (it probes libmd, GnuTLS, OpenSSL, BSD libc and CommonCrypto in turn). See TLS.md."
#endif

#if defined(SHA1_BACKEND_COMMONCRYPTO)
#  import <CommonCrypto/CommonDigest.h>
#elif defined(SHA1_BACKEND_BSDLIBC)
#  include <sys/types.h>
#  include <sha1.h>               /* OpenBSD/NetBSD libc: no extra link flag */
#elif defined(SHA1_BACKEND_LIBMD)
#  include <sys/types.h>
#  include <sha.h>                /* FreeBSD libmd: link with -lmd */
#elif defined(SHA1_BACKEND_OPENSSL)
#  include <openssl/evp.h>
#elif defined(SHA1_BACKEND_GNUTLS)
#  include <gnutls/gnutls.h>
#  include <gnutls/crypto.h>      /* link with -lgnutls */
#endif

#define SHA1_LEN 20

//====================================================================
@implementation NSData (SHA1)

//--------------------------------------------------------------------
-(NSData*)sha1Digest
{
  unsigned char out[SHA1_LEN];
  const unsigned char *p = (const unsigned char *)[self bytes];
  NSUInteger n = [self length];
  BOOL ok = NO;

#if defined(SHA1_BACKEND_COMMONCRYPTO)
  #pragma clang diagnostic push
  #pragma clang diagnostic ignored "-Wdeprecated-declarations"
  CC_SHA1_CTX ctx;
  CC_SHA1_Init(&ctx);
  while (n > 0)                 /* CC_LONG is 32-bit: feed in chunks */
    {
      CC_LONG chunk = (n > (1U << 30)) ? (1U << 30) : (CC_LONG)n;
      CC_SHA1_Update(&ctx, p, chunk);
      p += chunk;
      n -= chunk;
    }
  CC_SHA1_Final(out, &ctx);
  ok = YES;
  #pragma clang diagnostic pop

#elif defined(SHA1_BACKEND_BSDLIBC)
  SHA1_CTX ctx;
  SHA1Init(&ctx);
  while (n > 0)
    {
      unsigned int chunk = (n > (1U << 30)) ? (1U << 30) : (unsigned int)n;
      SHA1Update(&ctx, p, chunk);
      p += chunk;
      n -= chunk;
    }
  SHA1Final(out, &ctx);
  ok = YES;

#elif defined(SHA1_BACKEND_LIBMD)
  /* Use SHA1_Init/SHA1_Update/SHA1_Final with the macro aliases so the
     struct and functions always come from the same <sha.h> header,
     regardless of which library provides it.  libmd's SHA1_Final() writes
     the digest in big-endian (network) byte order, which is what RFC 6455
     requires.  No byteswap needed. */
  {
    SHA_CTX ctx;
    SHA1_Init(&ctx);
    while (n > 0)
      {
        unsigned int chunk = (n > (1U << 30)) ? (1U << 30) : (unsigned int)n;
        SHA1_Update(&ctx, p, chunk);
        p += chunk;
        n -= chunk;
      }
    SHA1_Final(out, &ctx);
    ok = YES;
  }

#elif defined(SHA1_BACKEND_OPENSSL)
  unsigned int len = 0;
  ok = (EVP_Digest(p, n, out, &len, EVP_sha1(), NULL) == 1
    && len == SHA1_LEN);

#elif defined(SHA1_BACKEND_GNUTLS)
  ok = (gnutls_hash_fast(GNUTLS_DIG_SHA1, p, n, out) == 0);
#endif

  return ok ? [NSData dataWithBytes: out length: SHA1_LEN] : nil;
}

//--------------------------------------------------------------------
-(NSString*)sha1HexString
{
  NSData *d = [self sha1Digest];
  if (d == nil)
    {
      return nil;
    }
  const unsigned char *b = (const unsigned char *)[d bytes];
  NSMutableString *s = [NSMutableString stringWithCapacity: SHA1_LEN * 2];
  NSUInteger i;
  for (i = 0; i < SHA1_LEN; i++)
    {
      [s appendFormat: @"%02x", b[i]];
    }
  return s;
}

@end
