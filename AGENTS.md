# AGENTS.md

This codebase uses GNUstep Base (the non-GUI Foundation implementation) and gnustep-make.

Before writing, reviewing, or building any Objective-C code here, load the `gnustep-base` skill. It covers the GNUstep coding style, memory management (ASSIGN/RELEASE/DESTROY, ENTER_POOL), exceptions, logging, gnustep-make build files, and portability between GNUstep and Apple Foundation.

Directories ending in .framework like GSWeb/GSWeb.framework are build libraries.

Before writing, reviewing, or editing any WO Component (`.wo`) and the  `.wod`, component templates files here, load the `wodynamic-elements` skill. It covers the WebObjects dynamic element set (WOString, WOConditional, WORepetition, WOHypertext, WOForm, WOPopUpButton, WOGenericContainer, WOComponentContent, WOSwitchComponent, etc.) and the equivalent GNUstep Web (GSWeb, GSW*) elements.

## Memory management: object ownership and autorelease

- Convenience constructors (`+array`, `+stringWithFormat:`, etc.) return **autoreleased** objects. Do **not** call `retain` on their result — the object is already owned by the enclosing autorelease pool.
- Do **not** call `autorelease` on an object you do not own. You may only `autorelease` an object you created with `alloc`/`new`/`copy`/`mutableCopy` (or explicitly `retain`ed).
- To build a collection and return it, just return the convenience-constructed object directly:

  ```objc
  NSMutableArray *result = [NSMutableArray array];
  // ... populate result ...
  return result;
  ```

- If you need to keep an object beyond the current scope, use `alloc/init` (which you own) and `autorelease` it when returning:

  ```objc
  NSMutableArray *result = [[[NSMutableArray alloc] init] autorelease];
  ```

- Never write `[[NSMutableArray array] retain]` followed by `[result autorelease]`. The `retain`/`autorelease` pair cancels out and is redundant; it also sets a trap for future edits.

## WO Component structure

GSWeb does NOT need `.woo` files within `.wo` wrappers. The `.woo` files are essentially unused beyond encoding detection. Since we default to UTF-8, we don't need them.

## Canonical sources vs. build output

- Edit only canonical sources. Never edit generated or build-output directories: `*.gswa` bundles (e.g. `GSWMonitor/Sources/GSWMonitor.gswa/`), `obj/`, and other build artifacts.

## Application architecture (GSWMonitor and similar GSWeb apps)

- Each app exposes its state through singleton accessors (e.g. `GSWMonitorConfig`, `GSWMonitorController`, `GSWMonitorComponent`). Pages read through these singletons; they never hold their own copies of the data.
- Persistent configuration lives in `site.json` (hosts, applications, site config). The config class is the source of truth and owns persistence (`writeToPath:` / `setDictionary:`).
- Live per-host state (instance lists, statistics) comes from each host's GSWTaskD over REST and is cached in the controller, refreshed on an `NSTimer` schedule.

