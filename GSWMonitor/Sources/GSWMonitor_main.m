#import <WebObjects/WebObjects.h>

int
main(int argc, const char *argv[])
{
  int                ret = 0;
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  ret = WOApplicationMain(@"GSWMonitor", argc, argv);
  [arp release];
  return ret;
}