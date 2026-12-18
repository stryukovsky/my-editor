#!/usr/bin/env python3
"""Update the default Node major and migrate its global packages."""

import re
from common import capture, main, nvm_source


def prepare() -> list[str]:
    source = nvm_source()
    previous = capture("bash", "-c", "\n".join([*source, "nvm version default"]))
    if not re.fullmatch(r"v\d+\.\d+\.\d+", previous):
        raise RuntimeError(
            "Set a default Node version with nvm alias default <version>"
        )
    major = previous.split(".")[0]
    return [
        *source,
        f'target="$(nvm version-remote {major})"',
        f'if [[ "$target" != {previous} ]]; then',
        f'  nvm install "$target" --reinstall-packages-from={previous}',
        "else",
        '  printf "Node %s is already up to date.\\n" "$target"',
        "fi",
        'nvm alias default "$target"',
        "nvm use default",
    ]


if __name__ == "__main__":
    raise SystemExit(
        main("Update the default Node major and migrate its global packages.", prepare)
    )
