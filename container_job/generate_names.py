import json
import os
import re


def generate_names(prefix: str) -> list[str]:
    if len(prefix) > 61 or not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", prefix):
        raise ValueError(
            "CONTAINER_PREFIX must contain lowercase letters, digits, or single "
            "hyphens, start and end with a letter or digit, and be at most 61 characters."
        )
    return [f"{prefix}-{index}" for index in range(1, 4)]


def main() -> None:
    print(json.dumps(generate_names(os.environ.get("CONTAINER_PREFIX", "worker"))))


if __name__ == "__main__":
    main()
