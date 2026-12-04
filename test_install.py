"""python3 -m unittest: install.sh run against a throwaway HOME."""

import json
import os
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))


class Install(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = self.tmp.name
        self.app = os.path.join(self.home, ".config/herdr-app")

    def tearDown(self):
        self.tmp.cleanup()

    def run_install(self, *args):
        env = {"HOME": self.home, "PATH": "/usr/bin:/bin"}
        return subprocess.run([os.path.join(HERE, "install.sh"), *args], env=env, capture_output=True, text=True)

    def path(self, *parts):
        return os.path.join(self.home, *parts)

    def herdr_home(self):
        os.makedirs(os.path.join(self.app, "layouts"))
        with open(os.path.join(self.app, "layouts/main.json"), "w") as f:
            json.dump({"id": "root", "children": [{"id": "sidebar", "children": [{"id": "sidebar-footer"}]}]}, f)

    def test_install_then_uninstall(self):
        self.assertEqual(self.run_install().returncode, 0)
        self.assertTrue(os.path.islink(self.path(".local/bin/claude-pick")))
        self.assertTrue(os.path.islink(self.path(".local/bin/claude-pick-refresh")))
        self.assertEqual(self.run_install("--uninstall").returncode, 0)
        self.assertFalse(os.path.lexists(self.path(".local/bin/claude-pick")))
        self.assertFalse(os.path.exists(self.path(".local/share/claude-pick")))

    def test_a_folder_that_is_not_ours_is_left_alone(self):
        os.makedirs(self.path(".local/share/claude-pick"))
        with open(self.path(".local/share/claude-pick/notes"), "w") as f:
            f.write("mine")
        self.assertEqual(self.run_install().returncode, 3)
        self.run_install("--uninstall")
        self.assertEqual(os.listdir(self.path(".local/share/claude-pick")), ["notes"])

    def test_herdr_panel_and_layout(self):
        self.herdr_home()
        self.assertEqual(self.run_install("--herdr").returncode, 0)
        with open(os.path.join(self.app, "layouts/claude-usage.json")) as f:
            sidebar = json.load(f)["children"][0]["children"]
        self.assertEqual([k["id"] for k in sidebar], ["usage", "sidebar-footer"])
        self.run_install("--uninstall")
        self.assertFalse(os.path.exists(os.path.join(self.app, "mods/claude-usage")))
        self.assertFalse(os.path.exists(os.path.join(self.app, "layouts/claude-usage.json")))

    def test_someone_elses_mod_gets_no_layout(self):
        self.herdr_home()
        os.makedirs(os.path.join(self.app, "mods/claude-usage"))
        self.assertEqual(self.run_install("--herdr").returncode, 3)
        self.assertFalse(os.path.exists(os.path.join(self.app, "layouts/claude-usage.json")))
        self.run_install("--uninstall")
        self.assertTrue(os.path.isdir(os.path.join(self.app, "mods/claude-usage")))


if __name__ == "__main__":
    unittest.main()
