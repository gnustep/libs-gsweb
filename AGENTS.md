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

## GSWTaskD's listen address vs. an app's bind host

Two host concepts that must not be conflated:

- **GSWTaskD's listen address.** GSWTaskD binds to **all interfaces** (`INADDR_ANY`) on port 1085, but it only **accepts connections from**:
  - loopback (`127.0.0.1`, `::1`),
  - any address assigned to the local machine (the taskd's own interfaces), and
  - the configured **WOMonitorHost** — set with the `--monitor-host <host>` flag or the `WOMonitorHost` environment variable; it may be a name or an IP (v4/v6) and is resolved at startup.

  Anything else is dropped at connection time. So the taskd's REST API is reachable at *any* local address:1085 — including an application's bind host — as long as the request originates from the same machine or from WOMonitorHost.
- **An application's bind host.** GSWeb applications (GSWMonitor included) bind to whatever `ip:port` they are configured with, which can be any interface (e.g. `172.16.3.1:5000`). Normally this is set in the web server config; in direct-connect mode (typical while developing) the app binds directly and you can reach it with a browser, curl, or any other tool — e.g. `http://www.example.org/wo/status` returns the app's status as JSON.

An instance is identified by `(bindHost, appName, port)`. The bind host appears in the REST command path (`/<command>/<app>/<bindHost>/<port>`) and in the status display. Because the taskd listens on all interfaces and accepts local sources, the bind host is **also a valid REST target**: GSWMonitor may connect to `http://<bindHost>:1085` to query or control that instance. When the monitor runs on the same machine as the taskd, connecting to the bind host works; a remote monitor must be the configured WOMonitorHost.

Remember to read an AGENTS.md in the USER's home config path if it exists

