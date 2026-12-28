/** GSWString.m - <title>GSWeb: Class GSWString</title>

   Copyright (C) 1999-2026 Free Software Foundation, Inc.

   Written by:	Manuel Guesdon <mguesdon@orange-concept.com>
   Date:        Jan 1999
   Written by:    David Wetzel <dave@turbocat.de>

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
#import "ThreadSafeDictionary.h"

static Class standardClass = Nil;

// Formatter caches: one formatter instance per format string.
static ThreadSafeDictionary *cachedNumberFormatters = nil;
static ThreadSafeDictionary *cachedDateFormatters = nil;

//====================================================================
@implementation GSWString

//--------------------------------------------------------------------
+ (void)initialize
{
  if (self == [GSWString class])
    {
      standardClass = [GSWString class];
      if (cachedNumberFormatters == nil)
        cachedNumberFormatters = [ThreadSafeDictionary new];
      if (cachedDateFormatters == nil)
        cachedDateFormatters = [ThreadSafeDictionary new];
    }
}

//--------------------------------------------------------------------
- (id)initWithName:(NSString *)aName
      associations:(NSDictionary *)associations
          template:(GSWElement *)template
{
  if ((self = [super initWithName:nil associations:nil template:nil]))
    {
      ASSIGN(_value, [associations objectForKey:value__Key]);
      if (_value == nil)
        {
          [NSException
             raise:NSInvalidArgumentException
            format:@"%s: no 'value' attribute specified.", __PRETTY_FUNCTION__];
        }
      ASSIGN(_valueWhenEmpty, [associations objectForKey:valueWhenEmpty__Key]);
      ASSIGN(_escapeHTML, [associations objectForKey:escapeHTML__Key]);
      ASSIGN(_dateFormat, [associations objectForKey:dateFormat__Key]);
      ASSIGN(_numberFormat, [associations objectForKey:numberFormat__Key]);
      ASSIGN(_formatter, [associations objectForKey:formatter__Key]);

      if (_dateFormat != nil || _numberFormat != nil || _formatter != nil)
        {
          _shouldFormat = YES;
        }
      else
        {
          _shouldFormat = NO;
        }

      if ((_dateFormat != nil && _numberFormat != nil)
          || (_formatter != nil && _dateFormat != nil)
          || (_formatter != nil && _numberFormat != nil))
        {
          [NSException raise:NSInvalidArgumentException
                      format:@"%s: Cannot have 'dateFormat' and 'numberFormat' "
                             @"attributes at the same time.",
                             __PRETTY_FUNCTION__];
        }
    }

  return self;
}

//--------------------------------------------------------------------
- (void)dealloc
{
  DESTROY(_dateFormat);
  DESTROY(_numberFormat);
  DESTROY(_formatter);
  DESTROY(_value);
  DESTROY(_escapeHTML);
  DESTROY(_valueWhenEmpty);

  [super dealloc];
}

//--------------------------------------------------------------------
- (NSString *)description
{
  return [NSString
    stringWithFormat:@"<%s %p - value=%@ dateFormat=%@ numberFormat=%@ "
                     @"escapeHTML=%@ formatter=%@>",
                     object_getClassName(self), (void *) self, _value,
                     _dateFormat, _numberFormat, _escapeHTML, _formatter];
}

//--------------------------------------------------------------------
- (NSFormatter *)_numberFormatterForFormatString:(NSString *)formatString
{
  NSNumberFormatter *formatter =
    [cachedNumberFormatters objectForKey:formatString];
  if (formatter == nil && formatString != nil)
    {
      formatter = [[[NSNumberFormatter alloc] init] autorelease];
      /* GSWeb formats numbers from Cocoa-style format strings such as
       * "0.000", "0,000,000" and "#,##0.00;-(#,##0.00)".  The default
       * 10_4 behavior formats through ICU and honours these format
       * strings: the digit positions set the (zero-padded) integer and
       * fraction digits, the grouping separators enable thousands
       * grouping, literal text around the digits is kept as a prefix or
       * suffix (so "0%" keeps its "%") and the ";negative" section
       * supplies the negative affixes (so "-(#,##0.00)" keeps its
       * parentheses).  No special formatter behavior is needed. */
      [formatter setFormat:formatString];
      [cachedNumberFormatters setObject:formatter forKey:formatString];
    }
  return formatter;
}

//--------------------------------------------------------------------
- (NSFormatter *)_dateFormatterForFormatString:(NSString *)formatString
{
  NSDateFormatter *formatter = [cachedDateFormatters objectForKey:formatString];
  if (formatter == nil && formatString != nil)
    {
      formatter = [[[NSDateFormatter alloc] init] autorelease];
      /* The format string is an ICU date pattern (for example
       * "HH:mm:ss (Z z) 'on' EEE, MMM dd yyyy").  The default formatter
       * behavior formats through ICU. */
      [formatter setDateFormat:formatString];
      [cachedDateFormatters setObject:formatter forKey:formatString];
    }
  return formatter;
}

//--------------------------------------------------------------------
- (NSFormatter *)formatterForComponent:(GSWComponent *)component
{
  id formatValue = nil;
  id formatter = nil;
  if (_formatter)
    {
      formatter = [_formatter valueInComponent:component];
    }
  else if (_dateFormat)
    {
      formatValue = [_dateFormat valueInComponent:component];
      if (formatValue)
        formatter = [self _dateFormatterForFormatString:formatValue];
    }
  else if (_numberFormat)
    {
      formatValue = [_numberFormat valueInComponent:component];
      if (formatValue)
        formatter = [self _numberFormatterForFormatString:formatValue];
    }
  return formatter;
}

//--------------------------------------------------------------------
// Falls back to default formatting for non-string values when no explicit
// formatter is available: Date -> yyyy/MM/dd, floating point ->
// #,##0.00;-(#,##0.00), other numbers -> 0.
- (NSFormatter *)formatterForInstance:(id)valueValue
                            component:(GSWComponent *)component
{
  NSFormatter *formatter = [self formatterForComponent:component];
  if (formatter == nil && valueValue != nil
      && ![valueValue isKindOfClass:[NSString class]])
    {
      if ([valueValue isKindOfClass:[NSDate class]])
        {
          formatter = [self _dateFormatterForFormatString:@"yyyy/MM/dd"];
        }
      else if ([valueValue isKindOfClass:[NSNumber class]])
        {
          const char *type = [(NSNumber *) valueValue objCType];
          if (type[0] == 'd' || type[0] == 'f')
            {
              formatter =
                [self _numberFormatterForFormatString:@"#,##0.00;-(#,##0.00)"];
            }
          else
            {
              formatter = [self _numberFormatterForFormatString:@"0"];
            }
        }
    }
  return formatter;
}

//--------------------------------------------------------------------
- (void)appendToResponse:(GSWResponse *)response inContext:(GSWContext *)context
{
  GSWComponent *component = [context component];

  if (_value == nil)
    {
      NSLog(@"%s:WARNING value binding is nil!", __PRETTY_FUNCTION__);
    }
  else
    {
      NSString *formattedValue = nil;
      id        valueValue = [_value valueInComponent:component];
      if (_shouldFormat)
        {
          NSFormatter *formatter = [self formatterForInstance:valueValue
                                                    component:component];
          if (formatter != nil)
            {
              NS_DURING
              {
                formattedValue =
                  [formatter stringForObjectValue:valueValue];
              }
              NS_HANDLER
              {
                formattedValue = nil;
                NSLog(@"%s: value '%@' of class '%@' cannot be formatted.",
                      __PRETTY_FUNCTION__, valueValue, [valueValue class]);
              }
              NS_ENDHANDLER
            }
        }
      else
        formattedValue = NSStringWithObject(valueValue);

      if ((formattedValue == nil || [formattedValue length] == 0)
          && _valueWhenEmpty != nil)
        {
          formattedValue = [_valueWhenEmpty valueInComponent:component];
          [response appendContentString:formattedValue];
        }
      else
        {
          if (formattedValue != nil)
            {
              BOOL flag = YES;
              if (_escapeHTML != nil)
                flag = [_escapeHTML boolValueInComponent:component];
              if (flag)
                [response appendContentHTMLConvertString:formattedValue];
              else
                [response appendContentString:formattedValue];
            }
        }
    }
}

@end
