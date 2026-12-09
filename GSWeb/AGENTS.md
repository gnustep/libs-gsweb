# GSWeb Build System Notes

## WO Compatibility Headers

The WO*.h files are symlinks to WebObjects.h, created automatically by the makefile.

**Do not create these files manually.** Instead, add the filename to the `WO_HEADER_FILES` list in `GNUmakefile`.

The mechanism is in `Makefile.postamble`:

```makefile
WebObjects.h: WebObjects/WebObjects.h
	$(ECHO_NOTHING)cp WebObjects/WebObjects.h .;$(END_ECHO)

$(WO_HEADER_FILES): WebObjects.h
	$(ECHO_NOTHING)$(LN_S) WebObjects.h $@;$(END_ECHO)
```

So when you need to add a new WO compatibility header:
1. Add the filename to `WO_HEADER_FILES` in `GNUmakefile`
2. The makefile will create the symlink automatically during build

## Example: Adding GSWAdminAction

To add a new class `GSWAdminAction` with a WO compatibility header:

1. Create the implementation files:
   - `GSWAdminAction.h` (the actual header)
   - `GSWAdminAction.m` (the implementation)

2. Add the naming define to `GSWWOCompatibility.h`:
   ```objc
   #define GSWAdminAction			WOAdminAction
   ```

3. Add to `GNUmakefile`:
   ```makefile
   GSW_OBJC_FILES = \
       ...
       GSWAdminAction.m \
       ...
   
   GSW_HEADER_FILES = \
       ...
       GSWAdminAction.h \
       ...
   
   WO_HEADER_FILES = \
       ...
       WOAdminAction.h \
       ...
   ```

4. The makefile will create `WOAdminAction.h -> WebObjects.h` automatically

## Code Style

- Method bodies should end with `}`, not `};`
- Do not add unnecessary semicolons after method closing braces
- Write clean, modern Objective-C code
- Do not include `$Revision$` or `$Date$` lines in file headers

The .woo files are essentially unused beyond encoding detection. The original WebObjects framework likely used them for more (component metadata, associations, etc.), but the GNUstep Web implementation only extracts the encoding.
And because we are defaulting to UTF-8 we do not need them.
