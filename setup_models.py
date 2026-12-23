#!/usr/bin/env python3
"""One-time download of Argos model data from checked pinned mirrors. Inference never uses this script."""
import json
from pathlib import Path, PurePosixPath
import shutil
import stat
import sys
import tempfile
import hashlib
import subprocess
import zipfile

MIRROR = "https://huggingface.co/TiberiuCristianLeon/Argostranslate/resolve/5943ac1866209da4a4d265445285a934b31d392b/"
MODELS = {
    "uk": ("translate-en_uk-1_4.argosmodel", "037ebc690c0f7287bff01b09006f76707d7089134205a91ef3d823a3c73811e3"),
}

def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

def fetch_model(archive, filename, expected_hash):
    # The browser-download option is useful if a CDN blocks command-line clients.
    local = Path(__file__).resolve().parent / filename
    if local.is_file():
        if sha256(local) == expected_hash:
            print(f"Використовую перевірений локальний файл {filename}.", flush=True)
            shutil.copyfile(local, archive)
            return
        print(f"Локальний {filename} не збігається з SHA256; спробую завантажити.", flush=True)
    urls = [
        MIRROR + filename,
        "https://argos-net.com/v1/" + filename,
        "https://cdn2.argosopentech.io/" + filename,
        "https://argosopentech.nyc3.digitaloceanspaces.com/argospm/" + filename,
    ]
    for url in urls:
        print(f"Джерело: {url}", flush=True)
        try:
            subprocess.run([
                "/usr/bin/curl", "--fail", "--location", "--proto", "=https",
                "--proto-redir", "=https", "--connect-timeout", "20",
                "--max-time", "900", "--retry", "1", "--progress-bar",
                "--output", str(archive), url,
            ], check=True)
            if sha256(archive) != expected_hash:
                raise ValueError("SHA256 не збігається, файл не встановлено.")
            print("SHA256 підтверджено.", flush=True)
            return
        except (OSError, subprocess.CalledProcessError, ValueError) as exc:
            print(f"Джерело недоступне або файл не пройшов перевірку: {exc}", flush=True)
            archive.unlink(missing_ok=True)
    raise RuntimeError(
        f"Усі джерела недоступні. Завантажте {MIRROR + filename} у браузері, "
        "збережіть файл поруч з Install.command і запустіть інсталяцію повторно."
    )

def complete(path, lang):
    try:
        data = json.loads((path / "metadata.json").read_text(encoding="utf-8"))
        return (data["from_code"] == "en" and data["to_code"] == lang
                and (path / "sentencepiece.model").is_file()
                and (path / "model" / "model.bin").is_file())
    except (OSError, ValueError, KeyError):
        return False

def install(root, lang, filename, expected_hash):
    dest = root / lang
    if complete(dest, lang):
        print(f"Модель {lang} вже встановлена.", flush=True)
        return
    print(f"Завантажую модель en → {lang}…", flush=True)
    with tempfile.TemporaryDirectory(dir=root) as directory:
        temp = Path(directory)
        archive = temp / "model.zip"
        fetch_model(archive, filename, expected_hash)
        extracted = temp / "data"
        extracted.mkdir()
        with zipfile.ZipFile(archive) as z:
            metadata = [PurePosixPath(i.filename) for i in z.infolist()
                        if PurePosixPath(i.filename).name == "metadata.json"]
            if len(metadata) != 1:
                raise ValueError("Невідомий формат пакета Argos")
            prefix = metadata[0].parent
            for info in z.infolist():
                p = PurePosixPath(info.filename)
                if p.is_absolute() or ".." in p.parts or stat.S_ISLNK(info.external_attr >> 16):
                    raise ValueError("Небезпечний шлях у пакеті")
                try:
                    rel = p.relative_to(prefix)
                except ValueError:
                    continue
                if not rel.parts or info.is_dir():
                    continue
                if not (rel.parts[0] == "model" or rel.name in
                        ("metadata.json", "sentencepiece.model", "LICENSE", "LICENSE.txt", "README.md")):
                    continue
                out = extracted.joinpath(*rel.parts)
                out.parent.mkdir(parents=True, exist_ok=True)
                with z.open(info) as src, out.open("wb") as tgt:
                    shutil.copyfileobj(src, tgt)
        if not complete(extracted, lang):
            raise ValueError(f"Неповна модель {lang}")
        if dest.exists():
            shutil.rmtree(dest)
        extracted.rename(dest)
    print(f"Модель {lang} готова.", flush=True)

if __name__ == "__main__":
    root = Path(sys.argv[1])
    root.mkdir(parents=True, exist_ok=True)
    for language, (filename, expected_hash) in MODELS.items():
        install(root, language, filename, expected_hash)
