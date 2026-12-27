# GSWTaskD Architecture and Design Decisions

## Instance Identification and Uniqueness

GSWTaskD maintains an in-memory array of AppInstance objects. Each AppInstance is uniquely identified by the combination of:

- **host**: The address the instance is bound to (e.g., "localhost", "172.16.3.1")
- **appName**: The application name (e.g., "DynamicElements")
- **port**: The network port the instance is listening on

This allows multiple instances of the same application to run simultaneously on different ports, and — because the bind host is part of the identity — different apps (or the same app) to share the same port on different network interfaces of the same machine.

The `appPath` (the full path to the application executable) is tracked per instance but is not part of the identity.

## Multiple Instance Support

The same application (on disk) can run multiple times on different ports:
- Port 8080: `/usr/local/GNUstep/Local/Library/WebApplications/DynamicElements.gswa/DynamicElements`
- Port 8081: `/usr/local/GNUstep/Local/Library/WebApplications/DynamicElements.gswa/DynamicElements`
- Port 8082: `/usr/local/GNUstep/Local/Library/WebApplications/DynamicElements.gswa/DynamicElements`

The same port can also be reused on different interfaces:
- `172.16.3.1:8080`: DynamicElements bound to the first interface
- `172.16.3.2:8080`: Another app bound to the second interface

Each instance is tracked separately in the `_instances` array.

## Instance Lifecycle States

GSWTaskD tracks these states in memory:
- "Not Running"
- "Running" 
- "Starting"
- "Stopping"
- "Unknown"

## WOMP Protocol Handling

When an application sends a WOMP message (lifebeat, hasStarted, willStop, willCrash), the server:

1. Extracts applicationName, applicationHost, and applicationPort from parameters
2. Looks for an existing instance matching appName + host + port combination
3. If not found, creates a new instance record
4. Updates the instance state and last activity timestamp
5. Returns appropriate response

## REST API Design

### Instance Management Commands

The host is a mandatory part of every instance command, because a machine
with multiple interfaces can bind different apps to the same port on
different addresses:

- `GET /list` - List all instances (returns JSON)
- `GET /details/<app>/<host>/<port>` - Get details for specific instance (returns JSON)
- `POST /launch/<app>/<host>/<port>` - Launch new instance
- `POST /terminate/<app>/<host>/<port>` - Terminate instance
- `POST /restart/<app>/<host>/<port>` - Restart instance
- `POST /kill/<app>/<host>/<port>` - Kill instance

### HTTP Status Codes
- **200 OK**: Successful operation
- **202 Accepted**: Instance already running (for launch commands)
- **400 Bad Request**: Invalid request parameters
- **404 Not Found**: Instance not found
- **500 Internal Server Error**: General failure
- **504 Gateway Timeout**: Communication timeout with external app

## Application Path Construction

Applications are located at:
```
/usr/local/GNUstep/Local/Library/WebApplications/<appName>.gswa/<appName>
```

The current working directory for launched instances is:
```
/usr/local/GNUstep/Local/Library/WebApplications
```

## Command Line Format

Applications are launched with:
```
<appPath> -WOHost <bind-address> -WOPort <port>
```

Where:
- `<appPath>`: Full path to the executable
- `-WOHost`: Bind address (defaults to "localhost")
- `-WOPort`: Port number to listen on

## Environment Variables

Each launched instance receives these environment variables:
- `WOApplicationName`: The application name
- `WOHost`: The bind address (the host from the command path)
- `WOPort`: The port number
- All parent environment variables (for library access, etc.)

## Memory Management

- Uses manual retain/release (no ARC)
- NSRecursiveLock for thread safety during access to instance lists
- Proper ASSIGN/RETAIN/RELEASE macros for property access
- Autorelease pools in command-line tools

## Security Model

- Authentication required for all management commands
- Only HTTP or HTTPS with reverse proxy secured
- Default password: "W0rldWith3fU1n" (for docs and selfsign tool only)
- Single WOMonitorHost: name or IP (v4/v6)

## Statistics and Monitoring

- Statistics are collected as a dictionary
- Default statistics collection interval: 60 seconds
- Statistics interval configurable via command-line flag
- GSWTaskD polls instances for statistics at the configured interval
- Statistics made available via REST API only (not pushed to central server)

## Instance Launch Behavior

When launching an instance:
1. Check if instance is already running (host + appName + port combination)
2. If already running, return 202 Accepted
3. If not running, create new AppInstance record
4. Launch the executable with proper command line and environment
5. Return 200 OK on successful launch

## Death Tracking

- Deaths are tracked per-instance in the `_deaths` array
- Automatic restart of died instances is NOT in scope currently
- When implementing restart logic, use exponential backoff

## Health Monitoring

- GSWeb instances send lifebeat signals to GSWTaskD
- If an instance fails to send a lifebeat signal, GSWTaskD logs it
- No automatic action is taken to restart instances that fail health checks

## Multi-Machine Support

- GSWTaskD runs locally on each application server
- GSWTaskD gets status updates from all apps on that machine
- WOMonitor talks via REST to each GSWTaskD
- No direct connection between WOMonitor and GSWTaskD instances
