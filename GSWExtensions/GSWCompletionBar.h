/* GSWCompletionBar.h - GSWeb: Class GSWCompletionBar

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
*/

#ifndef _GSWCompletionBar_h__
#define _GSWCompletionBar_h__

//==============================================================================
@interface GSWCompletionBar : GSWComponent
{
  int       _value;
  int       _showedValue;
  int       _valueMin;
  int       _valueMax;
  int       _cachedPercentValue;
  NSString *_backgroundColor;
  NSString *_barColor;
  NSString *_width;
  NSString *_align;
  NSString *_border;
  NSString *_numberformat;
}
- (BOOL)synchronizesVariablesWithBindings;
- (NSNumber *)value;
- (NSNumber *)showedValue;
- (NSNumber *)valueMin;
- (NSNumber *)valueMax;
- (NSNumber *)percentValue;
- (NSNumber *)percentNotValue;
- (BOOL)inProgress;
- (NSString *)notInProgressBackgroundColor;
- (NSString *)notInProgressColor;
- (NSString *)backgroundColor;
- (NSString *)barColor;
- (NSString *)width;
- (NSString *)align;
- (NSString *)border;
- (NSString *)numberformat;
@end

#endif // _GSWCompletionBar_h__
