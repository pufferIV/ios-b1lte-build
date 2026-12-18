#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
"""WidgetKit launchd dependencies must not remain in disabled.plist."""
from pathlib import Path
import importlib.util

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "b2l_launchd_policy", root / "scripts/b2l_launchd_policy.py"
)
policy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(policy)

existing = {
    "com.apple.duetactivityscheduler": True,
    "com.apple.imagent.embedded.auth": True,
    "com.apple.fairplayd.H2": False,
    "com.example.unrelated": True,
}
actual = policy.build_disabled_overrides(existing)
assert "com.apple.duetactivityscheduler" not in actual
assert "com.apple.imagent.embedded.auth" not in actual
assert actual["com.apple.fairplayd.H2"] is True
assert actual["com.example.unrelated"] is True
assert policy.build_disabled_overrides(actual) == actual
print("WidgetKit launchd dependency overrides: PASS")
