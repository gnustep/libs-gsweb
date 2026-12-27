# GSWMonitor Development Notes

## Phase 1 Implementation Status

### Completed

1. **Directory Structure**
   - Components/ with all .wo bundles
   - Sources/ with core classes
   - WebServerResources/ with CSS
   - Resources/ with configuration

2. **Core Classes**
   - GSWMonitor (main application - WOApplication subclass)
   - GSWMonitorConfig (configuration management)
   - GSWMonitorController (REST client - stubs)
   - GSWMonitorSession (authentication - WOSession subclass)
   - GSWMonitorComponent (base component)

3. **UI Components**
   - Main.wo - Login page
   - NavigationPage.wo - Navigation bar
   - HostsPage.wo - Host management
   - ApplicationsPage.wo - Application listing
   - AppDetailPage.wo - Application details
   - ConfigurePage.wo - Site configuration
   - HelpPage.wo - Help system

Each component consists of:
- `.html` - HTML template
- `.wod` - WebObjects declarations

4. **Styling**
   - Responsive CSS with mobile breakpoints
   - Box-based layout matching JavaMonitor
   - Navigation tabs
   - Form controls

### Current State

The implementation provides the basic structure and UI framework. The REST client methods in GSWMonitorController are currently stubs that return placeholder data.

### Next Steps (Phase 2+)

1. **Implement REST Client**
   - HTTP client for GSWTaskD communication
   - Authentication header handling
   - Error handling and retries

2. **Complete UI Logic**
   - Form handling
   - Session management
   - Instance operations (start/stop/restart/kill)

3. **Configuration Management**
   - Host configuration
   - Application configuration
   - Instance defaults

4. **Testing**
   - Unit tests for REST client
   - Integration tests with GSWTaskD
   - UI testing across browsers

## Architecture Decisions

### REST vs XML/WOMP

GSWMonitor uses REST API with JSON instead of XML-based WOMP protocol:
- Simpler to implement and maintain
- Modern web standards
- Better tooling support

### Multi-machine Support

Each GSWTaskD instance runs on its own host:
- GSWMonitor communicates via REST to each host
- No direct connection between GSWTaskD instances
- Centralized configuration in GSWMonitor

### Responsive Design

Modern CSS with flexbox/grid:
- Mobile-friendly navigation
- Touch-friendly button sizes
- Tables collapse to cards on small screens

## Component Structure

Each WO component is a directory under Sources/Components/ containing:
- **ComponentName.html** - HTML template
- **ComponentName.wod** - WebObjects declarations

Note: .woo files are not used in GNUstep Web beyond encoding detection, and since we default to UTF-8, they are unnecessary.

## Notes

- This is a complete rewrite, not a port
- Focus on simplicity and maintainability
- Follow GNUstep coding standards
- Use modern Objective-C patterns
- Prioritize security and reliability