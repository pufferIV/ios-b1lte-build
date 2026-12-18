/* SPDX-License-Identifier: BSD-2-Clause */
#include <assert.h>
#include <stdio.h>
#include "../userspace/metal/b2l_metal_process_policy.h"

int main(void)
{
    assert(b2l_metal_process_allowed("backboardd", false, false, false));
    assert(!b2l_metal_process_allowed("SpringBoard", false, false, false));
    assert(!b2l_metal_process_allowed("chronod", false, false, false));
    assert(!b2l_metal_process_allowed("iconservicesagent", false, false, false));
    assert(!b2l_metal_process_allowed("WidgetRenderer_Default", false, false, false));

    assert(b2l_metal_process_allowed("SpringBoard", false, true, false));
    assert(b2l_metal_process_allowed("chronod", false, true, false));
    assert(b2l_metal_process_allowed("iconservicesagent", false, true, false));
    assert(b2l_metal_process_allowed("WidgetRenderer_Default", false, true, false));

    /* Do not re-enable the known-unstable poster or WebKit GPU paths. */
    assert(!b2l_metal_process_allowed("SBRendererService", false, true, false));
    assert(!b2l_metal_process_allowed("com.apple.WebKit.GPU", false, true, false));
    assert(!b2l_metal_process_allowed("PosterBoard", false, true, false));

    /* Explicit app disable still wins over the icon/widget opt-in. */
    assert(!b2l_metal_process_allowed("WidgetRenderer_Default", false, true, true));
    assert(!b2l_metal_process_allowed("SpringBoard", false, true, true));

    /* The all-process override retains its historical highest precedence. */
    assert(b2l_metal_process_allowed("SBRendererService", true, false, true));
    assert(b2l_metal_process_allowed("com.apple.WebKit.GPU", true, false, true));
    puts("B2L Metal process policy: PASS");
    return 0;
}
