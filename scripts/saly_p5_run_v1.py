#!/usr/bin/env python3
"""Local SALY P5 chat adapter. No network, database, or image API."""
import argparse
import json
import os
import tempfile
from pathlib import Path

import saly_p5_chain_v1 as chain


def save(path, state):
    path = Path(path)
    fd, tmp = tempfile.mkstemp(prefix=".p5-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(state, stream, ensure_ascii=False, indent=1)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("command", choices=("start", "answer", "next"))
    ap.add_argument("text", nargs="?")
    ap.add_argument("--state", required=True)
    ap.add_argument("--response")
    args = ap.parse_args(argv)
    path = Path(args.state)
    if args.command == "start":
        if path.exists() or args.response is not None or args.text is None:
            ap.error("start requires literal text and a new state path")
        state = chain.start(args.text)
        step = chain.replay(state)
        save(path, state)
    else:
        if args.text is not None or (args.command == "answer") != (args.response is not None):
            ap.error("answer requires --response; next is read-only")
        state = json.loads(path.read_text(encoding="utf-8"))
        if args.command == "answer":
            step = chain.answer(state, json.loads(Path(args.response).read_text(encoding="utf-8")))
            save(path, state)
        else:
            step = chain.replay(state)
    print(json.dumps(step, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
