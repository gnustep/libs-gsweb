/** GSWResourceURL.m - <title>GSWeb: Class GSWResourceURL</title>

   Copyright (C) 1999-2003 Free Software Foundation, Inc.
   
   Written by:	Manuel Guesdon <mguesdon@orange-concept.com>
   Date:        Sep 1999
   
   $Revision$
   $Date$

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

//====================================================================
@interface GSWResourceURL (Private)
- (NSString*)_imageURL:(GSWContext*)context;
@end

//====================================================================
@implementation GSWResourceURL

//--------------------------------------------------------------------
-(void)dealloc
{
  [super dealloc];
}

//--------------------------------------------------------------------
-(NSString*)elementName
{
  return @"resource";
}

//--------------------------------------------------------------------
-(NSString*)valueAttributeName
{
  return @"value";
}

//--------------------------------------------------------------------
-(NSString*)urlAttributeName
{
  return @"src";
}

//--------------------------------------------------------------------
-(void)appendToResponse:(GSWResponse*)aResponse
              inContext:(GSWContext*)aContext
{
  if (aContext == nil || aResponse == nil) {
    return;
  }
  
  NSString *staticURL = nil;
  GSWComponent *aComponent = [aContext component];
  
  if (_src != nil) {
    staticURL = [_src valueInComponent:aComponent];
  }
  
  if (_filename != nil) {
    NSString *anImageURL = [self _imageURL:aContext];
    [aResponse _appendContentAsciiString:anImageURL];
  }
  else if (_value != nil || _pageName != nil) {
    [aResponse _appendContentAsciiString:[aContext componentActionURL]];
  }
  else if (staticURL != nil) {
    if ([staticURL isRelativeURL] && ![staticURL isFragmentURL]) {
      NSString *path = [aContext _urlForResourceNamed:staticURL inFramework:nil];
      if (path != nil) {
        [aResponse _appendContentAsciiString:path];
      }
      else {
        [aResponse _appendContentAsciiString:[aComponent baseURL]];
        [aResponse appendContentCharacter:'/'];
        [aResponse appendContentString:staticURL];
      }
    }
    else {
      [aResponse _appendContentAsciiString:staticURL];
    }
  }
  else if (_data != nil && _mimeType != nil) {
    NSString *urlAttributeValue = [GSWURLValuedElementData _dataURLInContext:aContext
                                                                         key:_key
                                                                        data:_data
                                                                    mimeType:_mimeType
                                                                 inComponent:aComponent];
    [aResponse _appendContentAsciiString:urlAttributeValue];
  }
}

@end
