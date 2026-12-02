"""Offline screenshot and optical regression with synthetic order identifiers."""
from pathlib import Path
import json
import tempfile
from saly_creative_dispatch_v4 import run

if __name__ == "__main__":
    for spec in json.loads(Path("sandbox/creative_factory/v4/screens.json").read_text()):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            run(spec,root/"screen.png",root/"receipt.json",None)
            receipt=json.loads((root/"receipt.json").read_text())
            assert len(receipt["ocr_proof"])==len(spec["copy"])
            print(spec["layout"],receipt["design_qa"]["score"],receipt["ocr_proof"])
