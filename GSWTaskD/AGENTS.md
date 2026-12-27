# AGENTS.md - GSWTaskD Development Guidelines

This document outlines the coding standards and memory management practices for GSWTaskD development.

> **Read the parent [AGENTS.md](../AGENTS.md) first.** It covers the shared
> memory-management and code-style rules for the whole repository, plus the
> "GSWTaskD's listen address vs. an app's bind host" section that explains how
> GSWTaskD binds to all interfaces but only accepts loopback, local, and
> WOMonitorHost connections, and why an application's bind host is a valid REST
> target. The notes below are GSWTaskD-specific and assume you have read the
> parent.

## Memory Management

GSWTaskD uses GNUstep Base with manual retain/release memory management. Follow these guidelines:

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
- GUI apps get a pool automatically (not applicable to GSWTaskD)

## Architecture Decisions

### Instance Identity and Uniqueness

- GSWTaskD maintains an in-memory array of AppInstance objects
- Each AppInstance is uniquely identified by: **host + appName + port**
- Multiple instances of the same application are supported (e.g., "MyApp" on ports 8080, 8081, 8082)
- Instance matching uses the combination of host + appName + port
- Same app on different ports = different instances (tracked separately)
- Same port on different hosts = different instances: a machine with multiple interfaces can bind the same port on different addresses (e.g., 172.16.3.1:8080 and 172.16.3.2:8080)
- The appPath is tracked per instance but is not part of the identity

### Command-Line Interface

GSWTaskD supports the following command-line flags:
- `--config <path>` - Configuration file path (default: `/etc/GSWTaskd/config.json`)
- `--port <number>` - Port to listen on (default: 1085)
- `--statistics-interval <seconds>` - Statistics collection interval (default: 60)
- `--logdir <directory>` - Directory for log files
- `--monitor-host <host>` - WOMonitorHost: the only remote source address
  allowed to connect (besides loopback and local-machine addresses). May be a
  name or IP (v4/v6). Falls back to the `WOMonitorHost` environment variable
  when the flag is absent.

### Configuration File Format

GSWTaskD uses a JSON configuration file with the following structure:

```json
{
  "password": "secret",
  "applications": [
    {
      "name": "MyApp",
      "instances": [
        {
          "id": 1,
          "port": 8181
        }
      ]
    }
  ]
}
```

- **password**: Password for GSWMonitor to connect to GSWTaskD
- **applications**: Array of application entries
- **instances**: Array with id and port for each app instance

Configuration reload behavior:
- Reload when the file on disk changed (with a small delay to ensure it's fully written)
- Reload when receiving HUP signal

### Instance Lifecycle States

GSWTaskD tracks these states in memory:
- "Not Running"
- "Running" 
- "Starting"
- "Stopping"
- "Unknown"

### WOMP Protocol Instance Registration

When an application sends a WOMP message (lifebeat, hasStarted, willStop, willCrash):
1. Extract applicationName, applicationHost, and applicationPort from parameters
2. Look for existing instance matching appName + host + port combination
3. If not found, create a new instance record automatically
4. Update the instance state and last activity timestamp
5. Return appropriate response

This allows any GSWeb application to automatically register itself with the task daemon.

### Death Tracking

- Deaths are tracked per-instance in the `_deaths` array
- Automatic restart of died instances is NOT in scope currently (may be added later)
- When implementing restart logic, use exponential backoff (try to restart slower over time)

### Instance Launch Behavior

When GSWTaskD launches an instance:

**Command Format:**
- `<appPath>/<appName>.gswa/<appName> -WOHost <host> -WOPort <port>`
- Example: `./DynamicElements.gswa/DynamicElements -WOHost 172.16.3.1 -WOPort 8080`

**Process Launch:**
- Use NSTask to launch the process
- Redirect stdout/stderr to log files in the configured logdir
- **IMPORTANT**: Copy the current environment variables to the child task
- This allows the child to find libraries and configuration from the parent environment

**Environment Variables for Child:**
- Child inherits parent's environment (DYLD_*, etc.)
- Child adds WOApplicationName, WOHost, WOPort
- Parent env is copied before setting these three variables

**Log Files:**
- Location: `<logdir>/<appName>-<port>.log`
- Each instance has its own log file
- Output from the child goes to its log file

**Current Directory:**
- Child processes run with CWD = parent's CWD
- Parent sets currentDirectoryPath to WebApplications directory before calling launchPath
- Actually: currentDirectoryPath = /usr/local/GNUstep/Local/Library/WebApplications
- Relative paths in args would resolve from this location

**Application Path Structure:**
- WebApplications directory: /usr/local/GNUstep/Local/Library/WebApplications
- Each app has a subdirectory: <name>.gswa/<name>
- Binary is at: <name>.gswa/<name> (executable)
- CurrentDirectoryPath = WebApplications directory
- launchPath = <WebApplications>/<name>.gswa/<name>

### Statistics and Monitoring

- Statistics are collected as a dictionary (whatever the GSWeb implementation provides)
- Default statistics collection interval: 60 seconds
- Statistics interval should be configurable via command-line flag
- GSWTaskD polls instances for statistics at the configured interval
- Statistics are made available via REST API only (not pushed to central server)

### Instance Management Commands

GSWTaskD supports these instance management commands:
- `Launch` - Start a new instance
- `Terminate` - Gracefully terminate an instance
- `Restart` - Restart an instance
- `Kill` - Forcefully kill an instance

Note: "Redirect" command is NOT supported (wotaskd doesn't have it either).

### REST API Response Format

- `/list` endpoint returns JSON with "instances" array
- `/details/<app>/<host>/<port>` endpoint returns JSON with detailed instance information
- All responses use Content-Type: application/json
- All dates in JSON responses are formatted as ISO8601 strings in GMT (Z timezone)
- Nil values are handled properly when building JSON dictionaries

### Instance Tracking

- Instance uniqueness is determined by: host + appName + port
- Multiple instances of same app on different ports = different instances
- Instance records are stored in _instances array
- Access via allInstances; matching is done on (host, appName, port)
- State and activity tracking via updateInstance: method

### Health Monitoring

- GSWeb instances send lifebeat signals to GSWTaskD
- If an instance fails to send a lifebeat signal, GSWTaskD logs it and tries again on the next timer
- No automatic action is taken to restart instances that fail health checks

### REST API Design

GSWTaskD provides a REST API with the following endpoints:

**URL Format:**
- `/list` - List all instances (GET)
- `/details/<app>/<host>/<port>` - Get details for specific instance (GET)
- `/launch/<app>/<host>/<port>` - Launch new instance (POST)
- `/terminate/<app>/<host>/<port>` - Terminate instance (POST)
- `/restart/<app>/<host>/<port>` - Restart instance (POST)
- `/kill/<app>/<host>/<port>` - Kill instance (POST)

The host is a mandatory part of every instance command: a machine with
multiple interfaces can bind the same port on different addresses, so an
instance is only fully identified by (host, appName, port).

**HTTP Methods:**
- GET for list and details operations
- POST for all other operations (launch, terminate, restart, kill)

**Instance Identity:**
- Instances are uniquely identified by: **host + appName + port**
- No separate instance ID needed
- Same app on different ports = different instances
- Same port on different hosts = different instances
- Multiple instances of same app can run simultaneously

**Instance Launch Command:**
- Format: `<appPath>/<appName>.gswa/<appName> -WOHost <host> -WOPort <port>`
- Example: `./DynamicElements.gswa/DynamicElements -WOHost 172.16.3.1 -WOPort 8080`
- Multiple instances: same app on different ports = different instances

**Log Files:**
- Location: `<logdir>/<appName>-<port>.log`
- Each instance has its own log file

### Security Model

- Authentication required for all management commands
- Only HTTP or HTTPS with reverse proxy secured (mail and webobjects do not support HTTPS)
- The daemon listens on all interfaces but filters by **source address**: only
  loopback (`127.0.0.1`, `::1`), addresses assigned to the local machine, and
  the configured WOMonitorHost are accepted; everything else is dropped at
  connection time
- If no WOMonitorHost is provided, only loopback and local-machine access is
  allowed (a remote monitor is then unreachable)
- Default password: "W0rldWith3fU1n" (for docs and selfsign tool only; production must change)
- Single WOMonitorHost: name or IP (v4/v6), set via `--monitor-host` or the
  `WOMonitorHost` environment variable

### Multi-Machine Support

- GSWTaskD runs locally on each application server
- GSWTaskD gets status updates from all apps on that machine
- WOMonitor talks via REST to each GSWTaskD
- No direct connection between WOMonitor and GSWTaskD instances

### Host roles (see parent AGENTS.md)

GSWTaskD binds to **all interfaces** (`INADDR_ANY`) on port 1085, but only
accepts connections from loopback (`127.0.0.1`, `::1`), any address assigned to
the local machine, and the configured **WOMonitorHost** (the `--monitor-host`
flag or the `WOMonitorHost` environment variable; a name or IP, resolved at
startup). Connections from anywhere else are dropped at accept time.

The `host` in an instance's REST command path (`/<command>/<app>/<host>/<port>`)
and in `/list` output is the **application's bind host**, which can be any
interface (e.g. `172.16.3.1`). Because the taskd listens on all interfaces and
accepts local sources, the bind host is **also a valid REST target**: GSWMonitor
running on the same machine may connect to `http://<bindHost>:1085` to query or
control that instance. A remote monitor must be the configured WOMonitorHost.
See the "GSWTaskD's listen address vs. an app's bind host" section in the parent
[AGENTS.md](../AGENTS.md).

## Copyright and Attribution

- Copyright (C) 2026 Free Software Foundation, Inc.
- Written by: David Wetzel <dave@turbocat.de>
- Date: Dec 2026
- License: GNU Library General Public License
