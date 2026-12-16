"""Regression contract for Flutter 3.50.2's pre-build Android package discovery."""
import re
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
ANDROID = ROOT / "android" / "app"
ANDROID_NS = "{http://schemas.android.com/apk/res/android}"
# Matches AndroidProject._androidNamespacePattern in the pinned Flutter SDK.
NAMESPACE = re.compile(r"""android {[\S\s]+namespace\s*=?\s*['"](.+)['"]""")
APPLICATION_ID = re.compile(r"""^\s*applicationId\s*=?\s*['"](.*)['"]\s*$""", re.M)


class AndroidDiscoveryTest(unittest.TestCase):
    def test_namespace_is_discoverable_before_gradle_runs(self):
        gradle = (ANDROID / "build.gradle.kts").read_text(encoding="utf-8")
        namespace = NAMESPACE.search(gradle)
        application_id = APPLICATION_ID.search(gradle)
        self.assertIsNotNone(namespace, "Flutter cannot discover the Android namespace")
        self.assertIsNotNone(application_id, "Missing Android application ID")
        self.assertEqual(namespace.group(1), application_id.group(1))
        self.assertEqual(namespace.group(1), "com.example.inbodysimpletracker")
        self.assertRegex(gradle, r"(?m)^android \{")
        self.assertIn("ApplicationExtension::class.java", gradle)
        self.assertNotIn("kotlinOptions {", gradle)

    def test_launcher_resolves_to_native_activity_without_manifest_package(self):
        gradle = (ANDROID / "build.gradle.kts").read_text(encoding="utf-8")
        namespace = NAMESPACE.search(gradle)
        self.assertIsNotNone(namespace)
        package = namespace.group(1)
        manifest = ET.parse(ANDROID / "src/main/AndroidManifest.xml").getroot()
        self.assertNotIn("package", manifest.attrib, "AGP namespace belongs in Gradle")
        launchers = [
            activity
            for activity in manifest.findall("./application/activity")
            if any(
                intent.find(f'action[@{ANDROID_NS}name="android.intent.action.MAIN"]') is not None
                and intent.find(f'category[@{ANDROID_NS}name="android.intent.category.LAUNCHER"]') is not None
                for intent in activity.findall("intent-filter")
            )
        ]
        self.assertEqual(len(launchers), 1)
        launcher = launchers[0]
        self.assertEqual(launcher.get(ANDROID_NS + "exported"), "true")
        name = launcher.get(ANDROID_NS + "name")
        self.assertIsNotNone(name)
        qualified = package + name if name.startswith(".") else name
        activity = ANDROID / "src/main/kotlin" / (qualified.replace(".", "/") + ".kt")
        self.assertTrue(activity.is_file())
        self.assertRegex(activity.read_text(encoding="utf-8"),
                         rf"(?m)^package {re.escape(package)}$")
        self.assertEqual(manifest.find("application").get(ANDROID_NS + "allowBackup"), "false")


if __name__ == "__main__":
    unittest.main()
