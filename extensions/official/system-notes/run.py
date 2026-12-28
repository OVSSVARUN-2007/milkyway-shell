#!/usr/bin/env python3
import json
import os
import sys

if "--status" in sys.argv:
    print(json.dumps({"ok": True, "id": os.environ.get("MILKYWAY_EXT_ID", "official.system-notes"), "status": "ready"}))
else:
    print("system-notes ready")
