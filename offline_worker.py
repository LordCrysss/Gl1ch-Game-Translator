#!/usr/bin/env python3
"""Offline inference over newline-delimited JSON on stdin/stdout. No network."""
import json
import sys
from pathlib import Path

class Engine:
    def __init__(self, root):
        self.root = Path(root)
        self.language = None
        self.translator = None
        self.tokenizer = None
        self.prefix = None

    def load(self, language):
        if language != "uk":
            raise ValueError("Непідтримувана мова")
        if self.language == language:
            return
        # Load the single Ukrainian model only once.
        self.language = None
        self.translator = None
        self.tokenizer = None
        self.prefix = None
        import ctranslate2
        import sentencepiece
        model = self.root / language
        metadata = json.loads((model / "metadata.json").read_text(encoding="utf-8"))
        self.tokenizer = sentencepiece.SentencePieceProcessor(model_file=str(model / "sentencepiece.model"))
        supported = ctranslate2.get_supported_compute_types("cpu")
        compute = "int8" if "int8" in supported else "float32"
        self.translator = ctranslate2.Translator(str(model / "model"), device="cpu",
                                               compute_type=compute, inter_threads=1, intra_threads=2)
        self.prefix = metadata.get("target_prefix") or None
        self.language = language

    def translate(self, language, lines):
        self.load(language)
        if not isinstance(lines, list) or len(lines) > 256 or any(not isinstance(x, str) for x in lines):
            raise ValueError("Некоректний список рядків")
        output = []
        jobs = []
        for line in lines:
            if not line.strip():
                output.append([])
                continue
            tokens = self.tokenizer.encode(line.strip(), out_type=str)
            # Split longer input into bounded chunks, not truncated input.
            indices = []
            for pos in range(0, len(tokens), 192):
                indices.append(len(jobs))
                jobs.append(tokens[pos:pos + 192])
            output.append(indices)
        decoded = []
        for offset in range(0, len(jobs), 8):
            batch = jobs[offset:offset + 8]
            prefixes = [[self.prefix] for _ in batch] if self.prefix else None
            results = self.translator.translate_batch(batch, target_prefix=prefixes,
                beam_size=2, max_decoding_length=384, replace_unknowns=True)
            for result in results:
                tokens = result.hypotheses[0]
                if self.prefix and tokens and tokens[0] == self.prefix:
                    tokens = tokens[1:]
                decoded.append(self.tokenizer.decode(tokens).strip())
        return [" ".join(decoded[i] for i in indices) for indices in output]

def serve(root):
    engine = Engine(root)
    for raw in sys.stdin:
        try:
            request = json.loads(raw)
            response = {"lines": engine.translate(request["language"], request["lines"])}
        except Exception as exc:
            response = {"error": str(exc)}
        print(json.dumps(response, ensure_ascii=True), flush=True)

if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: offline_worker.py MODEL_DIRECTORY")
    serve(sys.argv[1])
