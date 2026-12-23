#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
  echo "Потрібен Mac з Apple Silicon."; exit 1
fi
ROOT="$HOME/Library/Application Support/Gl1ch Game Translator/Offline"
mkdir -p "$ROOT"
PYTHON="$(command -v python3 || true)"
if [[ -z "$PYTHON" ]] || ! "$PYTHON" -c 'import sys,platform; assert sys.version_info >= (3,9) and platform.machine()=="arm64"'; then
  echo "Потрібен нативний Python 3.9+ для Apple Silicon. Встановіть Python з python.org та запустіть знову."; exit 1
fi
if [[ ! -x "$ROOT/venv/bin/python3" ]]; then
  "$PYTHON" -m venv "$ROOT/venv"
fi
VP="$ROOT/venv/bin/python3"
if ! "$VP" -c 'import ctranslate2,sentencepiece' >/dev/null 2>&1; then
  echo "Встановлюю локальний рушій перекладу…"
  "$VP" -m pip install --disable-pip-version-check --only-binary=:all: 'ctranslate2>=4.4,<5' 'sentencepiece>=0.2,<0.3'
fi
"$VP" setup_models.py "$ROOT/models"
echo "Перевіряю українську модель на Mac…"
"$VP" - "$ROOT/models" <<'PY'
import sys
from offline_worker import Engine
e = Engine(sys.argv[1])
result = e.translate("uk", ["Welcome, adventurer!", "Buy", ""])
assert len(result) == 3 and result[0] and result[1] and not result[2]
print("uk", result)
PY
echo "Локальний переклад готовий. Інтернет для перекладу більше не потрібен."
