#include <WebObjects/WebObjects.h>
#include "DynamicElements.h"

/* Those are just empty to make the demo work.
 * In an real application, you might want to add real code to these classes
 * and split them into separate files.
 */

@implementation DynamicElements
- (id) init
{
    [super init];
    return self;
}

/*
 * Direct action: reduce the WebSocket idle timeout to 10 seconds at
 * runtime. The WebSocket manager reads its own instance fields on
 * every poll iteration, so the running manager picks up the new value
 * on its next poll (~1 second). This demonstrates the safety timers
 * without waiting the full idle timeout.
 */
-(void)reduceIdleTimeout
{
  GSWWebSocketManager* manager;

  [[GSWApplication class] setWebSocketIdleTimeout:10.0];
  [[GSWApplication class] setWebSocketPongTimeout:3.0];

  /* The manager caches the values it read at startup, so also update
     the running manager directly. */
  manager=(GSWWebSocketManager*)[GSWApp webSocketManager];
  if (manager) {
    [manager setIdleTimeout:10.0];
    [manager setPongTimeout:3.0];
  }

  NSDebugMLLog(@"websocket",
               @"idle timeout reduced to 10 seconds at runtime");
}

@end

@interface Session: WOSession
@end

@implementation Session
@end

@interface DirectAction: WODirectAction
@end

@implementation DirectAction
@end

