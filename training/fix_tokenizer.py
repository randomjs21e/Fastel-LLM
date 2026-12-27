"""Remove the multimodal <image_soft_token> from a text-only merged tokenizer.

The Gemma 3 text checkpoint uses vocab_size=262144, but the multimodal tokenizer
adds <image_soft_token> with id 262144. llama.cpp's converter asserts that every
token id is strictly below vocab_size, so the text export must drop it.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

LIMIT = 262144


def main() -> None:
    folder = Path(sys.argv[1])
    tokenizer_path = folder / "tokenizer.json"
    tokenizer = json.loads(tokenizer_path.read_text(encoding="utf-8"))

    added = tokenizer.get("added_tokens", [])
    tokenizer["added_tokens"] = [
        t for t in added if int(t.get("id", 0)) < LIMIT
    ]

    vocab = tokenizer.get("model", {}).get("vocab")
    if isinstance(vocab, dict):
        for token in [k for k, v in vocab.items() if int(v) >= LIMIT]:
            del vocab[token]

    tokenizer_path.write_text(
        json.dumps(tokenizer, ensure_ascii=False), encoding="utf-8"
    )

    config_path = folder / "tokenizer_config.json"
    if config_path.exists():
        config = json.loads(config_path.read_text(encoding="utf-8"))
        decoder = config.get("added_tokens_decoder", {})
        config["added_tokens_decoder"] = {
            key: value
            for key, value in decoder.items()
            if int(key) < LIMIT
        }
        config.pop("image_token", None)
        config_path.write_text(
            json.dumps(config, ensure_ascii=False, indent=2), encoding="utf-8"
        )

    special_path = folder / "special_tokens_map.json"
    if special_path.exists():
        special = json.loads(special_path.read_text(encoding="utf-8"))
        special.pop("image_token", None)
        special_path.write_text(
            json.dumps(special, ensure_ascii=False, indent=2), encoding="utf-8"
        )

    print(f"Removed tokens with id >= {LIMIT} from {folder}")


if __name__ == "__main__":
    main()
