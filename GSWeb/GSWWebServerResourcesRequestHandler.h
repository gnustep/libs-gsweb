/** GSWWebServerResourcesRequestHandler.h - <title>GSWeb: Class GSWWebServerResourcesRequestHandler</title>

   Copyright (C) 2024 Free Software Foundation, Inc.
   
   Written by:	David Wetzel <dave@turbocat.de>
   Date: 	Dec 2024
   
   $Revision$
   $Date$
   $Id$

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

#ifndef _GSWWebServerResourcesRequestHandler_h__
#define _GSWWebServerResourcesRequestHandler_h__

#import "GSWRequestHandler.h"

@interface GSWWebServerResourcesRequestHandler : GSWRequestHandler
{
  NSString* _webServerResourcesPath;
}

-(GSWResponse*)handleRequest:(GSWRequest*)aRequest;
-(NSString*)_webServerResourcesPath;
-(NSString*)_filepathForUri:(NSString*)uri;
+(id)handler;

@end

#endif //GSWWebServerResourcesRequestHandler