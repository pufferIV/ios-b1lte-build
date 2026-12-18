/* SPDX-License-Identifier: BSD-2-Clause
 * Process admission policy for the B2L Metal device.
 *
 * Keep the home-screen rendering opt-in: the Mali path is still not safe for
 * PosterBoard/SBRendererService or WebKit GPU. WidgetRenderer_Default is part
 * of the WidgetKit rendering chain and must follow the same opt-in as the
 * SpringBoard/chronod/iconservicesagent icon path.
 */
#ifndef B2L_METAL_PROCESS_POLICY_H
#define B2L_METAL_PROCESS_POLICY_H

#include <stdbool.h>
#include <string.h>

static inline bool
b2l_metal_process_allowed(const char *process, bool gpu_all,
                          bool gpu_icons, bool gpu_apps_disabled)
{
    if (gpu_all)
        return true;
    if (process == NULL)
        return false;
    if (strcmp(process, "backboardd") == 0)
        return true;
    if (gpu_apps_disabled || !gpu_icons)
        return false;

    return strcmp(process, "SpringBoard") == 0 ||
           strcmp(process, "chronod") == 0 ||
           strcmp(process, "iconservicesagent") == 0 ||
           strcmp(process, "WidgetRenderer_Default") == 0;
}

#endif
