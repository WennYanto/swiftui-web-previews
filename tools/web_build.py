"""Turns engine/web from TypeScript into JavaScript. Needs Node, and no packages."""
import subprocess
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "strip_types.mjs"
NODE = (22, 18)  # the first version that runs TypeScript by itself


class WebError(Exception):
    pass


def check_node():
    needs = f"Node {NODE[0]}.{NODE[1]} or newer is needed: brew install node"
    try:
        version = subprocess.run(["node", "--version"], text=True, capture_output=True, check=True).stdout.strip()
    except (FileNotFoundError, subprocess.CalledProcessError):
        raise WebError(needs) from None
    if tuple(int(part) for part in version.lstrip("v").split(".")[:2]) < NODE:
        raise WebError(f"{needs} (found {version})")


def build(source: Path, target: Path) -> dict:
    """Returns the JavaScript files: name → path."""
    check_node()
    result = subprocess.run(["node", "--disable-warning=ExperimentalWarning", str(SCRIPT), str(source), str(target)],
                            text=True, capture_output=True)
    if result.returncode:
        raise WebError(f"engine/web doesn't compile:\n{result.stderr.strip()}")
    names = [path.stem + ".js" for path in source.glob("*.ts") if not path.name.endswith(".d.ts")]
    return {name: target / name for name in names}
