/** GSWCompletionBar.m - <title>GSWeb: Class GSWCompletionBar</title>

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

#include "GSWExtWOCompatibility.h"
#include "GSWCompletionBar.h"

//===================================================================================
@implementation GSWCompletionBar

- (BOOL)synchronizesVariablesWithBindings
{
  return NO;
}

//--------------------------------------------------------------------
- (int)_intValueForBinding:(NSString *)bindingName
              defaultValue:(int)defaultValue
{
  id binding = [self valueForBinding:bindingName];

  if (binding == nil)
    return defaultValue;
  if ([binding isKindOfClass:[NSNumber class]])
    return [binding intValue];
  return [[binding description] intValue];
}

//--------------------------------------------------------------------
- (NSString *)_stringValueForBinding:(NSString *)bindingName
{
  id binding = [self valueForBinding:bindingName];

  if (binding == nil)
    return nil;
  if ([binding isKindOfClass:[NSString class]])
    return binding;
  return [binding description];
}

//--------------------------------------------------------------------
- (void)appendToResponse:(GSWResponse *)aResponse
               inContext:(GSWContext *)aContext
{
  _valueMin = [self _intValueForBinding:@"valueMin" defaultValue:0];
  _valueMax = [self _intValueForBinding:@"valueMax" defaultValue:100];
  _backgroundColor = [self _stringValueForBinding:@"backgroundColor"];
  _barColor = [self _stringValueForBinding:@"barColor"];
  _width = [self _stringValueForBinding:@"width"];
  _align = [self _stringValueForBinding:@"align"];
  _border = [self _stringValueForBinding:@"border"];
  _numberformat = [self _stringValueForBinding:@"numberformat"];

  if (_backgroundColor == nil)
    _backgroundColor = @"#2020af";
  if (_barColor == nil)
    _barColor = @"#22aaff";
  if (_width == nil)
    _width = @"100%";
  if (_align == nil)
    _align = @"CENTER";

  _value = [self _intValueForBinding:@"value" defaultValue:_valueMin];
  _showedValue = _value;
  if (_valueMax <= _valueMin)
    {
      [NSException
         raise:NSInvalidArgumentException
        format:@"<%@> valueMax is smaller than or equal to valueMin !",
               NSStringFromClass([self class])];
    }
  if (_value > _valueMax)
    _value = _valueMax;
  if (_value < _valueMin)
    _value = _valueMin;

  [super appendToResponse:aResponse inContext:aContext];
}

//--------------------------------------------------------------------
- (NSNumber *)value
{
  return [NSNumber numberWithInt:_value];
}

//--------------------------------------------------------------------
- (NSNumber *)showedValue
{
  return [NSNumber numberWithInt:_showedValue];
}

//--------------------------------------------------------------------
- (NSNumber *)valueMin
{
  return [NSNumber numberWithInt:_valueMin];
}

//--------------------------------------------------------------------
- (NSNumber *)valueMax
{
  return [NSNumber numberWithInt:_valueMax];
}

//--------------------------------------------------------------------
- (NSNumber *)percentValue
{
  int number = (int) (100. * (_value - _valueMin) / (_valueMax - _valueMin));
  if (number < 1)
    number = 1;
  _cachedPercentValue = number;
  return [NSNumber numberWithInt:_cachedPercentValue];
}

//--------------------------------------------------------------------
- (NSNumber *)percentNotValue
{
  return [NSNumber numberWithInt:100 - _cachedPercentValue];
}

//--------------------------------------------------------------------
- (BOOL)inProgress
{
  return (_value < _valueMax && _value > _valueMin) ? YES : NO;
}

//--------------------------------------------------------------------
- (NSString *)notInProgressBackgroundColor
{
  if (_value == _valueMin)
    return _backgroundColor;
  return _barColor;
}

//--------------------------------------------------------------------
- (NSString *)notInProgressColor
{
  if (_value == _valueMax)
    return _backgroundColor;
  return _barColor;
}

//--------------------------------------------------------------------
- (NSString *)backgroundColor
{
  return _backgroundColor;
}

//--------------------------------------------------------------------
- (NSString *)barColor
{
  return _barColor;
}

//--------------------------------------------------------------------
- (NSString *)width
{
  return _width;
}

//--------------------------------------------------------------------
- (NSString *)align
{
  return _align;
}

//--------------------------------------------------------------------
- (NSString *)border
{
  return _border;
}

//--------------------------------------------------------------------
- (NSString *)numberformat
{
  return _numberformat;
}

@end
