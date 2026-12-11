"""Load local JSON configuration without embedding secrets in source code."""
from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any


def load_config() -> dict[str, Any]:
    config_path = Path(os.environ.get("WAREHOUSE_CONFIG", "config/settings.json"))
    if not config_path.exists():
        raise FileNotFoundError(
            f"Configuration file not found: {config_path}. "
            "Copy config/settings.example.json to config/settings.json."
        )
    with config_path.open("r", encoding="utf-8") as handle:
        return json.load(handle)
