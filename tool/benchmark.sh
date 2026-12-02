#!/usr/bin/env bash
# Benchmark complet du lot V3-1 (Linux, mode profile) :
#   1. génère l'univers de test (10 000 fiches, 30 000 liens, 50 toiles)
#      dans build/perf/univers s'il n'existe pas ;
#   2. mesure le démarrage à froid (3 lancements, --trace-startup) ;
#   3. lance integration_test/perf/benchmark_test.dart, qui écrit
#      build/perf/dernier.json et le compare à la référence.
#
#   tool/benchmark.sh                  # mesure + comparaison
#   PERF_MAJ_REFERENCE=1 tool/benchmark.sh   # + nouvelle référence
#
# À lancer écran déverrouillé, autres applis calmes.
set -euo pipefail
cd "$(dirname "$0")/.."

DOSSIER=build/perf
UNIVERS="${COFFRE:-$PWD/$DOSSIER/univers}"
mkdir -p "$DOSSIER"

if [ ! -d "$UNIVERS/Personnages" ]; then
  echo "Génération de l'univers de test dans $UNIVERS…"
  dart run integration_test/perf/generateur_univers.dart "$UNIVERS"
fi

echo "Démarrage à froid (3 lancements)…"
rm -f "$DOSSIER/demarrage.json"
valeurs=()
for i in 1 2 3; do
  flutter run --profile --trace-startup -d linux >/dev/null 2>&1 || true
  v=$(python3 -c "import json;print(json.load(open('build/start_up_info.json'))['timeToFirstFrameRasterizedMicros'])")
  valeurs+=("$v")
done
python3 - "$DOSSIER/demarrage.json" "${valeurs[@]}" <<'EOF'
import json, sys
v = sorted(int(x) for x in sys.argv[2:])
json.dump({"demarrage_ms": round(v[len(v) // 2] / 1000)}, open(sys.argv[1], "w"))
EOF
cat "$DOSSIER/demarrage.json"; echo

flutter drive -d linux --profile \
  --driver=test_driver/perf_driver.dart \
  --target=integration_test/perf/benchmark_test.dart \
  --dart-define=COFFRE="$UNIVERS"
