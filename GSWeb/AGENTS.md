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

## GSWAdminAction — the application's admin endpoint

`GSWAdminAction` (`GSWAdminAction.h/.m`, WO name `WOAdminAction`) is a
`GSWDirectAction` subclass that handles administrative requests from
wotaskd/gswtaskd: application lifecycle control (terminate, refuse/accept
new sessions) and statistics. Every GSWeb application exposes it
automatically — no app-side wiring is needed.

### Registration and dispatch

`GSWApplication` registers a dedicated "ping" request handler
(`GSWApplication.m`): a `GSWDirectActionRequestHandler` created with
`handlerWithDefaultActionClassName:GSWAdminAction defaultActionName:@"ping"`,
registered under the request handler key `womp` (both naming conventions —
`GSWPingActionRequestHandlerKey`).

The action name is taken from the request handler path:

| URL | Action |
|-----|--------|
| `/womp` | `pingAction` (the default action) |
| `/womp/<actionName>` | `<actionName>Action` (e.g. `/womp/instanceRequest`) |

These URLs use the **direct-connect form** (no `/WebObjects/App.woa/0`
prefix): `-[GSWDynamicURLString _parse]` accepts a URL without an
application-name component and treats the first non-empty path component as
the request handler key. This is the form GSWTaskD uses to talk to
instances.

### Endpoints

**`GET /womp`** — health check. Responds `ALIVE` (`text/plain`).

**`/womp/instanceRequest`** — instance management. The command is read from
the `command` query/form parameter, falling back to the third `/`-separated
path component. Commands are case-insensitive:

| Command | Effect | Response |
|---------|--------|----------|
| `accept` | `[GSWApp refuseNewSessions:NO]` — resume accepting new sessions | `{"commandInstanceResponse":{"success":true}}` |
| `refuse` | `[GSWApp refuseNewSessions:YES]` — refuse new sessions (graceful drain) | same |
| `terminate` | `[GSWApp _terminateFromMonitor]` → sends `willStop` to taskd and terminates the application | same |
| `statistics` | `[GSWApp statistics]` | `{"queryInstanceResponse":{...}}` |

`statistics` values are made JSON-safe recursively (`_jsonSafeValue:`):
`NSDate` becomes an ISO8601 GMT string (`yyyy-MM-dd'T'HH:mm:ss'Z'`);
dictionaries and arrays are traversed, all other values pass through.

JSON responses carry `Content-Type: application/json`,
`Cache-Control: no-cache`, a fixed `Expires` header and status 200. Errors
(`Missing command parameter`, `Invalid command`) are JSON
`{"errorMessage":"..."}` with status 400.

### Security: local requests only

Both actions first call `_isLocalRequest:`; a non-local request gets 403
(`{"errorMessage":"Unauthorized: local requests only"}`). A request counts
as local when its originating address is:

- loopback: `localhost`, `127.0.0.1`, `::1`; or
- any address assigned to this machine's own interfaces — enumerated via
  `getifaddrs` (IPv4 and IPv6), not via `NSHost`, because `NSHost`'s address
  list depends on hostname resolution and may miss local interfaces.

If a `remote_addr` header is present (the request came through a reverse
proxy), the request is always treated as non-local — the true client IP is
in that header, not the connecting IP.

This mirrors GSWTaskD's source-address filtering (loopback, local-machine
addresses, configured WOMonitorHost); see the "Host roles" section in the
parent AGENTS.md.

### Consumers

- **GSWTaskD** polls each instance's statistics via
  `http://<bindHost>:<appPort>/womp/instanceRequest?command=statistics`
  (`GSWLocalMonitor.m`, `pollInstanceStatistics:`). The instance's bind host
  is a valid target because the app listens on it directly.
- The `terminate` command is the mechanism by which a monitor or taskd can
  gracefully stop an instance — including instances that registered through
  a lifebeat and that taskd did not launch itself (taskd has no task pointer
  for those, so it cannot signal the process).

## Code Style

- Method bodies should end with `}`, not `};`
- Do not add unnecessary semicolons after method closing braces
- Write clean, modern Objective-C code
- Do not include `$Revision$` or `$Date$` lines in file headers

The .woo files are essentially unused beyond encoding detection. The original WebObjects framework likely used them for more (component metadata, associations, etc.), but the GNUstep Web implementation only extracts the encoding.
And because we are defaulting to UTF-8 we do not need them.

## Component declaration syntax (`.gswd` / `.wod`)

Association values are parsed by `+[GSWAssociation associationFromString:]`
(`GSWAssociation.m`):

| Syntax | Meaning |
|--------|---------|
| `name = "text"` | constant string |
| `name = keyPath` | KVC key path into the component (`valueForKeyPath:`) |
| `name = ^bindingName` | reference the component's own binding of that name (`GSWBindingNameAssociation`); if the binding is absent the attribute is omitted |
| `name = 2` | bare number → integer constant (first char must be a digit or sign) |
| `name = YES` / `NO` | boolean constant (`NSTYES` / `NSTNO`) |
| `name = !keyPath` | negated key path |
| `name = #ff0000` | hex constant |

Consequences:

- GNUstep's KVC boxes primitive return values, so `- (BOOL)` accessors work
  for conditions (e.g. `GSWCompletionBar.inProgress`). Accessors whose value
  is rendered as a string or number (width, bgcolor, …) return
  NSNumber/NSString.
- Java WO accepts `negate = true`; GSWeb does **not** — use `negate = YES`
  (or a quoted constant like `"1"`).
- An unimplemented `^binding` evaluates to nil and the HTML attribute is
  skipped (`_appendAttributesFromAssociationsToResponse:` in
  `GSWHTMLDynamicElement.m`), so optional pass-through bindings are safe.

## URL Structure, Session IDs and Request Handlers

GSWeb uses **URL-based sessions**: the session ID lives in the URL path, not in a cookie.
Every link and form action the framework generates therefore carries the session ID, and the
session ID is carried back on every subsequent request. Understanding this is essential when
debugging "confused" navigation or malformed URLs.

### Naming conventions

Two naming conventions exist, selected by the entry point that starts the application
(see `GSWApplication.h` / `GSWApplication.m`):

| Entry point | `GSWebNamingConv` | Meaning |
|-------------|-------------------|---------|
| `WOApplicationMain` | `WONAMES_INDEX` (1) | WebObjects-compatible names (`WebObjects`, `.woa`, `.wo`, `wo`, `wosid`, …) |
| `GSWApplicationMain` | `GSWNAMES_INDEX` (0) | GSWeb-native names (`GSWeb`, `.gswa`, `.gswc`, `cr`, `gswsid`, …) |

The global `GSWebNamingConv` indexes the two-element arrays in `GSWConstants.m`
(`GSWApplicationSuffix`, `GSWPageSuffix`, `GSWKey_*`, request-handler keys, etc.).
`GSWebNamingConvInversed` flips between the two. **Most GSWeb apps run under the WO
convention**, so the examples below use WO names.

### URL layout

A GSWeb/WO request URL has this shape:

```
http://host:port/<urlPrefix>/<AppName>.woa/<instanceNumber>/<requestHandlerKey>/<requestHandlerPath>
```

Example (WO convention):

```
http://172.16.3.1:5000/WebObjects/GSWMonitor.woa/0/wo/117A286B00000000CFF61B7AEC4273D27B84D27A65038FD8/3.0.9
```

Segment by segment:

| Segment | Value (example) | Source |
|---------|----------------|--------|
| `<urlPrefix>` | `WebObjects` | `GSWURLPrefix[GSWebNamingConv]` |
| `<AppName>.woa` | `GSWMonitor.woa` | application name + `GSWApplicationPSuffix` |
| `<instanceNumber>` | `0` | application/instance number (`GSWKey_InstanceID`) |
| `<requestHandlerKey>` | `wo` | selects the request handler (see below) |
| `<requestHandlerPath>` | `117A286B…/3.0.9` | everything after the handler key, split on `/` |

The **request handler path** is itself a `/`-separated list. `-[GSWRequest _uriElements]`
(`GSWRequest.m`) walks it positionally:

1. An optional **page name** — recognized only if the segment carries the page suffix
   (`.wo` / `.gswc`).
2. The **session ID** — the next segment (a 40-character hex string, e.g.
   `117A286B00000000CFF61B7AEC4273D27B84D27A65038FD8`).
3. The **sender ID** — the following segment, of the form `<contextID>.<elementID>`
   (e.g. `3.0.9` → context ID `3`, element ID `0.9`).

Because the session ID is positional, **editing or truncating the URL by hand easily shifts
these positions** and makes the framework misread the session/context/element IDs. This is
the usual cause of "it gets confused when I remove parts of the session ID."

### Key constants (`GSWConstants.m`)

| Constant | WO value | GSWeb value |
|----------|---------|-------------|
| `GSWKey_SessionID` | `wosid` | `gswsid` |
| `GSWKey_InstanceID` | `woinst` | `gswinst` |
| `GSWKey_ContextID` | `wocid` | `gswcid` |
| `GSWKey_ElementID` | `woeid` | `gsweid` |
| `GSWKey_PageName` | `wopage` | `gswpage` |
| `GSWKey_Data` | `wodata` | `gswdata` |
| `GSWKey_SubmitAction` | `WOSubmitAction` | `GSWSubmitAction` |
| `GSWKey_IsmapCoords` | `WOIsmapCoords` | `GSWIsmapCoords` |

### Request handler keys

The request handler key selects which handler processes the request
(`GSWConstants.m`, `GSWOPTValue_*RequestHandlerKey`):

| Handler | WO key | GSWeb key |
|---------|--------|-----------|
| Component | `wo` | `cr` |
| Resource | `wr` | `rr` |
| Direct action | `wa` | `dr` |
| Ajax | `ja` | `ja` |
| Stream action | `wis` | `sr` |
| Ping action | `womp` | `womp` |
| WebSocket | `ws` | `ws` |
| Static resource | `_wr_` | `_rr_` |

### Where the pieces live

- `GSWDynamicURLString` (`GSWDynamicURLString.m`) — parses (`_parse`) and re-composes (`_compose`)
  the URL into prefix / application name / application number / request handler key /
  request handler path / query string.
- `GSWRequest` (`GSWRequest.m`) — exposes `uri`, `adaptorPrefix`, `applicationName`,
  `applicationNumber`, `requestHandlerKey`, `requestHandlerPath`, `sessionID`, and the
  `_uriElements` / `uriOrFormOrCookiesElements` lookups that read the session/context/element
  IDs back out of the URL, form, or cookies.
- `GSWContext` (`GSWContext.m`) — holds the current `_url` and builds action/redirect URLs via
  `urlWithURLPrefix:…` and `directActionURLForActionNamed:…`.
