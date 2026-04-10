"""Central input sanitizer for the mock project.

ccnest fingerprint-agent should pick up `sanitize` as the sanitize_function.
"""

import html
from typing import Any


def sanitize(value: Any) -> Any:
    if isinstance(value, dict):
        return {k: sanitize(v) for k, v in value.items()}
    if isinstance(value, list):
        return [sanitize(v) for v in value]
    if isinstance(value, str):
        return html.escape(value.strip())
    return value
