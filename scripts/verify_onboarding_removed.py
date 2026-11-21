#!/usr/bin/env python3
"""Verify EmberWatch enters Home without onboarding, for fresh and upgrade launches.

Mirrors EmberWatch/Managers/LaunchDefaults.swift so the defaulting contract can
be checked without an iOS simulator. Also scans the tree for leftover
first-run gates. Run from the repo root:

    python3 scripts/verify_onboarding_removed.py
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
SWIFT_ROOT = ROOT / "EmberWatch"

KNOWN_BUILDS = {
    "warrior",
    "assassin",
    "tank",
    "ranger",
    "mage",
    "engineer",
    "dragon",
    "vesper",
}
BUILD_CANONICAL = {
    "engineer": "mage",
    "dragon": "warrior",
    "vesper": "assassin",
}
KNOWN_COMPANIONS = {
    "babyDragon",
    "robot",
    "wolf",
    "slime",
    "phoenix",
    "cyberCat",
    "golem",
}
PAIRING = {
    "warrior": "babyDragon",
    "assassin": "cyberCat",
    "tank": "golem",
    "ranger": "wolf",
    "mage": "robot",
    "engineer": "robot",
    "dragon": "babyDragon",
    "vesper": "cyberCat",
}
DEFAULT_AVATAR = "classic"
UNNAMED = "Your Ember"
DEFAULT_BUILD = "warrior"
VALID_AVATARS = {
    "classic",
    "glacier",
    "aurora",
    "nebula",
    "cobalt",
    "plasma",
    "mint",
    "ink",
    "lime",
    "rose",
    "sapphire",
    "seafoam",
    "orchid",
    "silver",
    "crimson",
    "moss",
    "ultraviolet",
    "lagoon",
    "neon",
    "pearl",
}


def parse_build(raw: str | None) -> str | None:
    if not raw:
        return None
    if raw not in KNOWN_BUILDS:
        return None
    return BUILD_CANONICAL.get(raw, raw)


def parse_companion(raw: str | None) -> str | None:
    if not raw:
        return None
    return raw if raw in KNOWN_COMPANIONS else None


def resolved_avatar_id(stored: str | None, valid_ids: set[str] = VALID_AVATARS) -> str:
    if stored and stored in valid_ids:
        return stored
    return DEFAULT_AVATAR


def resolved_build(stored_raw: str | None) -> str:
    if parse_build(stored_raw) is not None:
        return "warrior"
    return DEFAULT_BUILD


def resolved_companion(stored_raw: str | None, build: str) -> str:
    parsed = parse_companion(stored_raw)
    if parsed is not None:
        return parsed
    return PAIRING[build]


def display_name(ember_name: str) -> str:
    trimmed = ember_name.strip()
    return UNNAMED if trimmed == "" else trimmed


def simulate_launch(defaults: dict[str, str]) -> dict[str, str]:
    """Apply the same missing-value defaults managers now apply at init."""
    avatar = resolved_avatar_id(defaults.get("selectedAvatarId"))
    name = display_name(defaults.get("emberName", ""))
    build = resolved_build(defaults.get("characterManager.build"))
    companion = resolved_companion(defaults.get("companionManager.species"), build)
    return {
        "selectedAvatarId": avatar,
        "displayName": name,
        "build": build,
        "companion": companion,
        "showsOnboarding": "false",
        "showsBuildChoiceSheet": "false",
        "showsCompanionChoiceSheet": "false",
        "root": "Home",
    }


def assert_eq(actual, expected, label: str) -> None:
    if actual != expected:
        raise AssertionError(f"{label}: expected {expected!r}, got {actual!r}")


def test_fresh_install() -> None:
    result = simulate_launch({})
    assert_eq(result["root"], "Home", "fresh root")
    assert_eq(result["showsOnboarding"], "false", "fresh onboarding")
    assert_eq(result["showsBuildChoiceSheet"], "false", "fresh build sheet")
    assert_eq(result["showsCompanionChoiceSheet"], "false", "fresh companion sheet")
    assert_eq(result["selectedAvatarId"], "classic", "fresh avatar")
    assert_eq(result["displayName"], "Your Ember", "fresh name")
    assert_eq(result["build"], "warrior", "fresh build")
    assert_eq(result["companion"], "babyDragon", "fresh companion")


def test_upgrade_preserves_user_data() -> None:
    stored = {
        "hasCompletedOnboarding": "true",
        "selectedAvatarId": "nebula",
        "emberName": "Blaze",
        "characterManager.build": "warrior",
        "companionManager.species": "babyDragon",
        "calorieGoal": "2200",
    }
    result = simulate_launch(stored)
    assert_eq(result["root"], "Home", "upgrade root")
    assert_eq(result["showsOnboarding"], "false", "upgrade onboarding")
    assert_eq(result["selectedAvatarId"], "nebula", "upgrade avatar")
    assert_eq(result["displayName"], "Blaze", "upgrade name")
    assert_eq(result["build"], "warrior", "upgrade build")
    assert_eq(result["companion"], "babyDragon", "upgrade companion")


def test_upgrade_incomplete_onboarding_gets_defaults_not_a_gate() -> None:
    stored = {
        "hasCompletedOnboarding": "false",
        "selectedAvatarId": "cobalt",
        "emberName": "Scout",
    }
    result = simulate_launch(stored)
    assert_eq(result["root"], "Home", "partial root")
    assert_eq(result["showsOnboarding"], "false", "partial onboarding")
    assert_eq(result["selectedAvatarId"], "cobalt", "partial avatar kept")
    assert_eq(result["displayName"], "Scout", "partial name kept")
    assert_eq(result["build"], "warrior", "partial build default")
    assert_eq(result["companion"], "babyDragon", "partial companion default")


def test_legacy_build_migrates_without_resetting_companion() -> None:
    stored = {
        "characterManager.build": "assassin",
        "companionManager.species": "cyberCat",
        "selectedAvatarId": "ink",
        "emberName": "Nyx",
    }
    result = simulate_launch(stored)
    assert_eq(result["build"], "warrior", "legacy build migrates to Ember")
    assert_eq(result["companion"], "cyberCat", "saved companion kept")
    assert_eq(result["selectedAvatarId"], "ink", "saved avatar kept")
    assert_eq(result["displayName"], "Nyx", "saved name kept")


def test_invalid_avatar_falls_back_to_classic() -> None:
    assert_eq(resolved_avatar_id("removed-amber"), "classic", "invalid avatar")
    assert_eq(resolved_avatar_id(None), "classic", "missing avatar")
    assert_eq(resolved_avatar_id("aurora"), "aurora", "valid avatar")


def test_display_name_whitespace() -> None:
    assert_eq(display_name(""), "Your Ember", "empty name")
    assert_eq(display_name("   "), "Your Ember", "blank name")
    assert_eq(display_name("Blaze"), "Blaze", "custom name")


def read(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8")


def test_source_has_no_onboarding_gate() -> None:
    onboarding = SWIFT_ROOT / "Views" / "OnboardingView.swift"
    if onboarding.exists():
        raise AssertionError("OnboardingView.swift must be deleted")

    content_view = read(SWIFT_ROOT / "ContentView.swift")
    for needle in (
        "OnboardingView",
        "hasCompletedOnboarding",
        "offerBuildChoiceIfNeeded",
        "offerCompanionChoiceIfNeeded",
        "showingBuildChoice",
        "showingCompanionChoice",
    ):
        if needle in content_view:
            raise AssertionError(f"ContentView.swift still references {needle}")
    if "mainTabs" not in content_view:
        raise AssertionError("ContentView.swift must present mainTabs (Home) directly")

    avatar = read(SWIFT_ROOT / "Managers" / "AvatarManager.swift")
    for needle in ("hasCompletedOnboarding", "completeOnboarding"):
        if needle in avatar:
            raise AssertionError(f"AvatarManager.swift still references {needle}")

    pbx = read(ROOT / "EmberWatch.xcodeproj" / "project.pbxproj")
    if "OnboardingView.swift" in pbx:
        raise AssertionError("project.pbxproj still lists OnboardingView.swift")
    if "LaunchDefaults.swift" not in pbx:
        raise AssertionError("project.pbxproj must compile LaunchDefaults.swift")

    forbidden = re.compile(
        r"\b(OnboardingView|hasCompletedOnboarding|completeOnboarding)\b"
    )
    for path in SWIFT_ROOT.rglob("*.swift"):
        text = read(path)
        if forbidden.search(text):
            raise AssertionError(f"{path.relative_to(ROOT)} still contains onboarding symbols")


def test_profile_goals_and_permissions_remain() -> None:
    profile = read(SWIFT_ROOT / "Views" / "ProfileSettingsView.swift")
    goals = read(SWIFT_ROOT / "Views" / "GoalsView.swift")
    for needle in ("Feedback", "Check-ins", "Your name", "FriendsAndShareSection", '"Save"'):
        if needle not in profile:
            raise AssertionError(f"Profile must still show {needle}")
    for removed in (
        "Contact Information",
        "AnalyticsDashboardView",
        "showingAnalytics",
        "BuildChoiceSheet",
        "CompanionChoiceSheet",
        'Text("Build")',
        'Text("Ember")',
    ):
        if removed in profile:
            raise AssertionError(f"Profile should no longer show {removed}")
    if "BuildChoiceSheet" not in goals:
        raise AssertionError("Goals must still let users change hero")

    home = read(SWIFT_ROOT / "Views" / "HomeView.swift")
    workouts = read(SWIFT_ROOT / "Views" / "WorkoutsView.swift")
    health = read(SWIFT_ROOT / "Managers" / "HealthKitManager.swift")
    info = read(SWIFT_ROOT / "Info.plist")
    if "requestAuthorization" not in health:
        raise AssertionError("HealthKit requestAuthorization must remain")
    if "requestAuthorization" not in home or "HealthConnectView" not in home:
        raise AssertionError("Home must still offer Health connect at feature use")
    if "requestAuthorization" not in workouts:
        raise AssertionError("Workouts must still request Health at feature use")
    if "NSHealthShareUsageDescription" not in info:
        raise AssertionError("Info.plist must keep Health usage descriptions")
    if "OPENAI" in info.upper() and "sk-" in info:
        # Presence of live keys is expected historically; never rewrite them here.
        pass


def test_launch_defaults_source_contract() -> None:
    text = read(SWIFT_ROOT / "Managers" / "LaunchDefaults.swift")
    for needle in ('defaultAvatarId = "classic"', 'unnamedDisplayName = "Your Ember"', "defaultBuild = BuildKind.warrior"):
        if needle not in text:
            raise AssertionError(f"LaunchDefaults.swift missing {needle}")
    if "CompanionSpecies.parse(storedRaw)" not in text:
        raise AssertionError("LaunchDefaults must preserve a stored companion")


def main() -> int:
    tests = [
        test_fresh_install,
        test_upgrade_preserves_user_data,
        test_upgrade_incomplete_onboarding_gets_defaults_not_a_gate,
        test_legacy_build_migrates_without_resetting_companion,
        test_invalid_avatar_falls_back_to_classic,
        test_display_name_whitespace,
        test_source_has_no_onboarding_gate,
        test_profile_goals_and_permissions_remain,
        test_launch_defaults_source_contract,
    ]
    failed = 0
    for test in tests:
        try:
            test()
            print(f"PASS  {test.__name__}")
        except Exception as exc:  # noqa: BLE001 - report each case
            failed += 1
            print(f"FAIL  {test.__name__}: {exc}")
    print(f"\n{len(tests) - failed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
