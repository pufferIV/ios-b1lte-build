# SPDX-License-Identifier: BSD-2-Clause
"""Small, testable policy helpers for the prepared iOS launchd override list."""

WIDGETKIT_REQUIRED_SERVICES = (
    "com.apple.duetactivityscheduler",
    "com.apple.imagent.embedded.auth",
)
UNSUPPORTED_SERVICES = {
    # No FairPlay hardware implementation is available in this port.
    "com.apple.fairplayd.H2": True,
}


def build_disabled_overrides(existing):
    """Preserve unrelated overrides, but never disable WidgetKit dependencies."""
    result = dict(existing)
    for label in WIDGETKIT_REQUIRED_SERVICES:
        result.pop(label, None)
    result.update(UNSUPPORTED_SERVICES)
    return result
