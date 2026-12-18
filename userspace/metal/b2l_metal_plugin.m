/* SPDX-License-Identifier: BSD-2-Clause
 * B1L-0080, Metal M6b: the plug-in Metal loads for IOAcceleratorES when the kernel's switch b2l_metal_ui is on
 * (MetalPluginName B2LMetalv168, MetalPluginClassName B2LMetalUIDevice; B2LMetalAccel.cpp). It is a thin bundle over
 * Scion's Mali driver, libhakiosmetal (linked by its install name, so every process shares the one image the tests and
 * M6a also load): B2LMetalUIDevice is HakiosMetalDevice, shown ONLY to processes admitted by the policy below.
 * Log prefix "b2l-plugin:" (kern.hakios.say).
 */
#import <Foundation/Foundation.h>
#include <IOKit/IOKitLib.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>
#include "b2l_metal_process_policy.h"

@interface HakiosMetalDevice : NSObject
- (instancetype)initWithAcceleratorPort:(io_service_t)port;
@end

@interface B2LMetalUIDevice : HakiosMetalDevice
@end

static void
psay(const char *format, ...)
{
	char line[400], out[440];
	va_list ap;
	va_start(ap, format);
	vsnprintf(line, sizeof(line), format, ap);
	va_end(ap);
	snprintf(out, sizeof(out), "b2l-plugin: %s", line);
	(void)sysctlbyname("kern.hakios.say", NULL, NULL, out, strlen(out));
}

@implementation B2LMetalUIDevice
- (instancetype)initWithAcceleratorPort:(io_service_t)port
{
	/* B1L-0292: home-screen icons and WidgetKit are opt-in because their live
	 * RenderBox paths were not correct when first enabled. The shader disk
	 * cache and buffer reuse work have since reduced their startup/memory cost.
	 *
	 * b2l_gpu_icons=1 admits SpringBoard, chronod, iconservicesagent AND
	 * WidgetRenderer_Default. The latter was accidentally left out of the
	 * original three-process allow-list, so WidgetKit extensions could launch
	 * but their renderer still had no Mali device.
	 *
	 * SBRendererService / PosterBoard remains excluded: its CoreImage
	 * parallax path has produced renderer aborts on this Mali port. WebKit GPU
	 * remains excluded because its pages rendered white.
	 */
	const char *me = getprogname();
	char args[1024] = "";
	size_t len = sizeof(args) - 1;
	(void)sysctlbyname("kern.bootargs", args, &len, NULL, 0);
	bool all = strstr(args, "b2l_gpu_all=1") != NULL;
	bool icons = strstr(args, "b2l_gpu_icons=1") != NULL;
	bool apps_disabled = strstr(args, "b2l_gpu_apps=0") != NULL;
	if (!b2l_metal_process_allowed(me, all, icons, apps_disabled))
		return nil;

	psay("%s (pid %d) asks for a device: the Mali's", me ? me : "(unknown)", getpid());
	self = [super initWithAcceleratorPort:port];
	psay("device %s", self != nil ? "made" : "NOT made");
	return self;
}
@end
