# AGENTS.md - GSWMonitor Development Guidelines

This document outlines the coding standards and memory management practices for GSWMonitor development.

> **Read the parent [AGENTS.md](../AGENTS.md) first.** It covers the shared
> memory-management and code-style rules for the whole repository, plus the
> "GSWTaskD's listen address vs. an app's bind host" section that explains how
> GSWTaskD binds to all interfaces but only accepts loopback, local, and
> WOMonitorHost connections, and why an application's bind host is a valid REST
> target. The notes below are GSWMonitor-specific and assume you have read the
> parent.

## Memory Management

GSWMonitor is a GSWeb Application using the GSWeb framework and as such uses GNUstep Base with manual retain/release memory management. Follow these guidelines:

### Ownership Rules

- **You own objects** from methods named `alloc`, `new...`, `copy`, `mutableCopy` (and `retain`)
- **You do NOT own** objects you merely receive (including from convenience constructors, which autorelease)
- Balance retains and releases within a block of code
- A received object stays valid for the current method (until the owning object is messaged or the pool drains)

### Portability Macros

Use the GNUstep portability macros for portable memory code:

| Macro | Meaning |
|-------|---------|
| `RETAIN(x)` | `[x retain]` |
| `RELEASE(x)` | `[x release]` |
| `AUTORELEASE(x)` | `[x autorelease]` |
| `ASSIGN(var, val)` | retain `val`, release old `var`, assign (nil-safe) |
| `ASSIGNCOPY(var, val)` | copy `val`, release old, assign |
| `ASSIGNMUTABLECOPY(var, val)` | mutableCopy variant |
| `DESTROY(var)` | release `var` and set it to `nil` |
| `ENTER_POOL` / `LEAVE_POOL` | bracket a block with its own autorelease pool |
| `DEALLOC` | `[super dealloc]` (absent under ARC) |

### Setter Pattern

**BAD** - Never do this (leaks the old value):
```objc
- (void)setNextShutdown:(NSDate *)date
{
    _nextShutdown = [date copy];  // BUG: old value leaked!
}
```

**GOOD** - Use ASSIGN macro (retains new, releases old):
```objc
- (void)setNextShutdown:(NSDate *)date
{
    ASSIGN(_nextShutdown, date);  // retains new, releases old
}
```

**ALSO GOOD** - Use ASSIGNCOPY if you need to copy the value:
```objc
- (void)setNextShutdown:(NSDate *)date
{
    ASSIGNCOPY(_nextShutdown, date);  // copies new, releases old
}
```

### Creating then Storing Through Setter

```objc
Foo *tmp = [[Foo alloc] init];
[self setFoo:tmp];
RELEASE(tmp);               // undo the alloc's ownership; setter retained its own
```

### Autorelease Pools

**Command-line tools must create their own autorelease pool:**

```objc
ENTER_POOL
    // work here; autoreleased objects are freed at LEAVE_POOL
LEAVE_POOL
```

Pools nest; `autorelease` always uses the most recent one. Use a nested pool inside long loops to bound memory.

### Convenience Constructors

**BAD** - Never wrap convenience constructors in AUTORELEASE:
```objc
NSMutableArray *deaths = AUTORELEASE([NSMutableArray array]);  // WRONG!
```

**GOOD** - Convenience constructors already return autoreleased objects:
```objc
NSMutableArray *deaths = [NSMutableArray array];  // OK, already autoreleased
```

**BAD** - Never use AUTORELEASE on alloc/init:
```objc
NSString *msg = AUTORELEASE([[NSString alloc] initWithFormat:@"%@", text]);  // WRONG!
```

**GOOD** - Use AUTORELEASE only if you need to balance an alloc:
```objc
NSString *msg = [[NSString alloc] initWithFormat:@"%@", text];  // You own this
// ... later when done with it:
RELEASE(msg);
```

**BEST** - Use the autoreleased convenience constructor:
```objc
NSString *msg = [NSString stringWithFormat:@"%@", text];  // Autorelease is done for you
```

### dealloc

Without ARC: release every owned object ivar, free memory you obtained directly, close files/connections, then call super last.

```objc
- (void)dealloc
{
    RELEASE(items);
    NSZoneFree(NULL, buffer);   // NULL = default zone
    DEALLOC
}
```

### Method Reference

| Method | Effect on retain count / notes |
|--------|--------------------------------|
| `retain` | +1 |
| `release` | -1 (dealloc at 0) |
| `autorelease` | -1 later, when pool drains |
| `+alloc`, `+allocWithZone:` | returns object with count 1 |
| `copy`, `mutableCopy` (+ `WithZone:`) | returns copy with count 1 (you own it) |
| `init...` | initializes receiver, count unchanged |
| `new...` | alloc + init, you own result |
| `dealloc` | frees immediately, regardless of count; never call directly except `[super dealloc]` via `DEALLOC` |
| convenience constructors | return autoreleased objects |

## Code Style

- Method bodies should end with `}`, not `};`
- Do not add unnecessary semicolons after method closing braces
- Write clean, modern Objective-C code
- Do not include `$Revision$` or `$Date$` lines in file headers
- Use `#import` for Objective-C headers, `#include` for plain C headers
- Include `<Foundation/Foundation.h>` in implementation files

## Class Design

- Classes/functions/globals: `CapitalizedWords` with library prefix
- Methods/ivars: `lowerCamelCase`
- Leading underscore marks private ivars
- Setter: `setFoo:` / getter: `foo`
- Use `instancetype` for return type of initializers
- Prefer accessors (even inside the class) so retain/release lives in one place

## Memory Safety

- Never use arbitrary user text as an `NSLog` format string
- Write `NSLog(@"%@", str)` not `NSLog(str)`
- Check `respondsToSelector:` before sending messages to `id` objects that might not implement them
- Messaging `nil` is a silent no-op - don't rely on the return value for non-object return types
- Collections retain members, reject `nil` - use `[NSNull null]` as placeholder
- Never mutate a collection while enumerating it

## Testing

- Build with `make asan=yes` during development to catch overflows and leaks
- Never ship with ASAN enabled
- Use `[obj trackOwnership]` for debugging memory issues (requires `GNUstepBase/NSObject+GNUstepBase.h`)

## GNUstep Conventions

- Follow GNUstep coding standards and patterns
- Use GNUstep Base library classes (Foundation framework equivalent)
- Non-GUI programs must create their own autorelease pool
- GUI and GSWeb apps get a pool automatically

## WO Components

We use WO Names in this directory. So Dynamic Elements are prefixed `WO` and not `GSW`.

Before writing, reviewing, or editing any WO Component (`.wo`, `.woo`, `.definitions`, component templates), load the `wodynamic-elements` skill. It covers the WebObjects dynamic element set (WOString, WOConditional, WORepetition, WOHypertext, WOForm, WOPopUpButton, WOGenericContainer, WOComponentContent, WOSwitchComponent, etc.) and the equivalent GNUstep Web (GSWeb, GSW*) elements.
The skill has authority over what you might find in the GSW directory.

The .woo files are essentially unused beyond encoding detection. The original WebObjects framework likely used them for more (component metadata, associations, etc.), but the GNUstep Web implementation only extracts the encoding.
And because we are defaulting to UTF-8 we do not need them.

## Architecture Decisions

ARTEFACTS:

- Files in the obj directory are object files 
- Files in the \*.gswa directory are the build app, you do not edit those

### Canonical sources vs. build output

- Edit only the canonical templates under `Sources/Components/<Name>.wo/` (`.html` / `.wod`).
- The `Sources/GSWMonitor.gswa/` directory is build output (the assembled web application bundle). Never edit it directly; changes there are lost on the next build.

### Application architecture

- GSWMonitor exposes its state through singleton accessors: `GSWMonitorConfig` (persistent configuration, source of truth), `GSWMonitorController` (REST client + per-host cache, refreshed on an `NSTimer` schedule), `GSWMonitorComponent` (session/component layer).
- Persistent configuration lives in `site.json` (hosts, applications, site config). The config class owns persistence via `writeToPath:` / `setDictionary:`.
- Page components read through these singletons; they never hold their own copies of the data.

### GSWTaskD REST contract

See the "GSWTaskD's listen address vs. an app's bind host" section in the
parent [AGENTS.md](../AGENTS.md). GSWTaskD binds to **all interfaces** on port
1085 but only accepts connections from loopback, local-machine addresses, and
the configured WOMonitorHost. Two host concepts matter here:

- **The taskd's REST address** is the connection *target* used for `/list`
  polling. The hosts in the config's `hostArray` are these taskd REST addresses
  (e.g. `localhost`, which reaches the taskd over loopback).
- **An instance's bind host** is the `host` field the taskd reports. It can be
  any interface (e.g. `172.16.3.1`). Because the taskd listens on all
  interfaces and accepts local sources, the bind host is **also a valid REST
  target** when the monitor runs on the same machine.

The contract:

- `GET http://<taskdRestAddress>:1085/list` returns `{"instances": [...]}` (or
  `{}` when empty). Each instance dict has keys `appName`, `appPath`, `host`
  (the **bind host**), `port` (a **string**), `state`, `lastActivity`, and
  `statistics` (a nested dict).
- Instance commands use the path `/<command>/<app>/<bindHost>/<port>`:
  `details` (GET), `launch`, `terminate`, `restart`, `kill` (POST). The bind
  host is mandatory in the path. The connection may go to the bind host
  directly (the taskd listens on all interfaces and accepts local sources), so
  the single-host command path works even when the bind host differs from the
  taskd's `hostArray` address.
- An instance is identified by the combination **(bindHost, appName, port)** —
  the same rule on both the monitor and taskd sides.

### Multi-Machine Support

- GSWTaskD runs locally on each application server and binds to all interfaces,
  but only accepts loopback, local-machine, and WOMonitorHost connections
- GSWTaskD gets status updates from all apps on that machine
- GSWMonitor talks via REST to each GSWTaskD's REST address (the `hostArray`
  entry, e.g. `localhost:1085`); a remote monitor must be that machine's
  configured WOMonitorHost

## Copyright and Attribution

- Copyright (C) 2026 Free Software Foundation, Inc.
- Written by: David Wetzel <dave@turbocat.de>
- Date: Dec 2026
- License: GNU Library General Public License
