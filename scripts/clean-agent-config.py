"""Remove tool-specific settings and generated project state."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tomllib


home = Path.home()
config_home = Path(os.environ.get("XDG_CONFIG_HOME", home / ".config"))
modes = {"headroom", "tokensave"}
if len(sys.argv) < 2 or sys.argv[1] not in modes:
    raise SystemExit(f"usage: {sys.argv[0]} {{{'|'.join(sorted(modes))}}} [root ...]")
mode, *roots = sys.argv[1:]
names = {"tokensave"} if mode == "tokensave" else {"headroom", "serena", "codebase-memory-mcp"}
tool = re.compile(r"(?<![a-z0-9])(?:" + "|".join(sorted(names)) + r")(?![a-z0-9])", re.I)
proxy = re.compile(r"https?://(?:127\.0\.0\.1|localhost):8787(?:/|$)")
jsonc_comments = re.compile(r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', re.S)
jsonc_commas = re.compile(r'("(?:\\.|[^"\\])*")|,(?=\s*[}\]])')
state_names = {f".{name}" for name in names}
opencode = config_home / "opencode"

def uses_tool(value):
    return bool(tool.search(value))


def clean_json(value):
    if isinstance(value, dict):
        return {
            key: clean_json(item)
            for key, item in value.items()
            if key.lower() not in names
            and not (key.startswith(("HEADROOM_", "TOKENSAVE_")) and uses_tool(key))
            and not (
                mode == "headroom"
                and key in {"baseURL", "base_url", "openai_base_url", "ANTHROPIC_BASE_URL", "OPENAI_BASE_URL",
                            "ANTHROPIC_FOUNDRY_BASE_URL", "ANTHROPIC_VERTEX_BASE_URL"}
                and isinstance(item, str)
                and proxy.match(item)
            )
        }
    if isinstance(value, list):
        return [
            clean_json(item)
            for item in value
            if not (isinstance(item, str) and uses_tool(item))
            and not (
                isinstance(item, dict)
                and isinstance(item.get("command"), str)
                and uses_tool(item["command"])
            )
        ]
    return value


def clean_settings(settings):
    keys = {
        "mcp", "mcpServers", "enabledMcpjsonServers", "disabledMcpjsonServers",
        "hooks", "permissions", "permission", "env", "provider", "instructions",
        "plugin", "plugins",
    }
    cleaned = dict(settings)
    for key in keys & settings.keys():
        cleaned[key] = clean_json(settings[key])
    if "projects" in settings:
        cleaned["projects"] = {
            path: clean_settings(project) for path, project in settings["projects"].items()
        }
    return cleaned


def clean_toml(original):
    expected = tomllib.loads(original)
    sections = {"mcp_servers"}
    if mode == "headroom":
        sections.add("model_providers")
        if expected.get("model_provider") == "headroom":
            expected.pop("model_provider")
            original = re.sub(r'(?m)^model_provider\s*=\s*["\']headroom["\'].*\n?', "", original)
        base_url = expected.get("openai_base_url", "")
        if isinstance(base_url, str) and proxy.match(base_url):
            expected.pop("openai_base_url")
            original = re.sub(r"(?m)^openai_base_url[ \t]*=.*\n?", "", original)
    for section in sections:
        values = expected.get(section, {})
        removed = set(values) & names
        for name in removed:
            values.pop(name)
            header = rf'(?m)^\[{section}\.(?:{name}|"{name}"|\'{name}\')(?:\.|\])'
            original = re.sub(header + r'[^\n]*\n(?:(?!\[)[^\n]*\n?)+', "", original)
        if removed and not values:
            expected.pop(section)
    if mode == "headroom":
        original = re.sub(r"(?im)^# --- .*headroom.* ---\s*\n", "", original)
    if tomllib.loads(original) != expected:
        raise ValueError("TOML cleanup would change unrelated settings")
    return original


def clean_file(path):
    if not path.is_file():
        return
    original = path.read_text()
    if path.name.startswith("config.toml"):
        updated = clean_toml(original)
    else:
        text = original
        has_comments = False
        if ".jsonc" in path.name:
            has_comments = any(match[1] is None for match in jsonc_comments.finditer(text))
            text = jsonc_comments.sub(lambda match: match[1] or " ", text)
            text = jsonc_commas.sub(lambda match: match[1] or "", text)
        settings = json.loads(text)
        clean = clean_settings(settings)
        if has_comments and clean != settings:
            raise ValueError("has comments that a rewrite would delete. Remove the tool's entries by hand, then rerun")
        updated = json.dumps(clean, indent=2, ensure_ascii=False) + "\n" if clean != settings else original
        if clean_settings(clean) != clean:
            raise ValueError(f"Could not fully clean {path}")
    if updated != original:
        path.write_text(updated)
        print(f"Cleaned {path}")


def remove_project_state(path):
    tracked = subprocess.run(
        ["git", "-C", str(path.parent), "ls-files", "--", path.name],
        capture_output=True,
        check=False,
    )
    if tracked.returncode and (
        tracked.returncode != 128 or any((parent / ".git").exists() for parent in path.parents)
    ):
        raise RuntimeError(tracked.stderr.decode().strip())
    if tracked.stdout:
        raise RuntimeError(f"Review tracked tool state before removing {path}")
    if path.is_symlink():
        path.unlink()
    else:
        shutil.rmtree(path)
    print(f"Removed {path}")


claude = Path(os.environ.get("CLAUDE_CONFIG_DIR", home / ".claude"))
codex = Path(os.environ.get("CODEX_HOME", home / ".codex"))
paths = {
    home / ".claude.json", claude / ".claude.json", claude / "settings.json",
    claude / "settings.local.json", claude / "settings.json.bak",
    codex / "config.toml", codex / "config.toml.bak",
    opencode / "opencode.json", opencode / "opencode.json.bak", opencode / "opencode.jsonc",
}
ignored = {".git", ".venv", "node_modules"}
visited = set()
for root in roots:
    for directory, children, files in os.walk(root):
        path = Path(directory).resolve()
        if path in visited:
            children[:] = []
            continue
        visited.add(path)
        for name in state_names.intersection(children):
            remove_project_state(path / name)
            children.remove(name)
        children[:] = [name for name in children if name not in ignored]
        if path.name == ".claude":
            paths.update(path / name for name in files if name in {"settings.json", "settings.local.json"})
        if path.name == ".codex" and "config.toml" in files:
            paths.add(path / "config.toml")
        paths.update(path / name for name in files if name in {".mcp.json", "opencode.json", "opencode.jsonc"})
for path in sorted({path.resolve() for path in paths}):
    try:
        clean_file(path)
    except ValueError as error:
        raise SystemExit(f"{path}: {error}") from error
