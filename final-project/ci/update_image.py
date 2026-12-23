"""Update the image used by both the web Deployment and migration Job."""
import argparse
from pathlib import Path
import re

import yaml


def update_image(path: Path, repository: str, tag: str) -> None:
    if not re.fullmatch(r"[0-9]{12}\.dkr\.ecr\.[a-z0-9-]+\.amazonaws\.com/[a-z0-9]+(?:[._/-][a-z0-9]+)*", repository):
        raise ValueError("Provide an ECR repository URL without a scheme or tag.")
    if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}", tag):
        raise ValueError("Provide a valid image tag of 1-128 characters.")
    values = yaml.safe_load(path.read_text())
    if not isinstance(values, dict) or not isinstance(values.get("image"), dict):
        raise ValueError("The values file must contain an image map.")
    image = values["image"]
    if not {"repository", "tag"} <= image.keys():
        raise ValueError("The image map must contain repository and tag.")
    if image["repository"] == repository and image["tag"] == tag:
        return
    image.update(repository=repository, tag=tag)
    path.write_text(yaml.safe_dump(values, sort_keys=False))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("values", type=Path)
    parser.add_argument("repository")
    parser.add_argument("tag")
    args = parser.parse_args()
    try:
        update_image(args.values, args.repository, args.tag)
    except (OSError, ValueError, yaml.YAMLError) as error:
        parser.exit(1, f"Image update failed: {error}\n")
