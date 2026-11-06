"""Canonical private media reference discovery shared with recovery tooling."""
import re

MEDIA = re.compile(r'/api/v1/media/(videos|photos|documents|evidence)/([a-f0-9]{32}\.(?:mp4|mov|webm|avi|pdf|jpg|png|webp))(?![A-Za-z0-9._-])')


def references(value):
    """Reject unknown internal formats instead of issuing an incomplete backup."""
    result = set()
    if isinstance(value, dict):
        for child in value.values():
            result.update(references(child))
    elif isinstance(value, list):
        for child in value:
            result.update(references(child))
    elif isinstance(value, str):
        for start in re.finditer(r'/api/v1/media/', value):
            match = MEDIA.match(value, start.start())
            if match is None:
                raise ValueError('Unrecognized internal media reference; recovery inventory needs review')
            result.add('/'.join(match.groups()))
    return result
