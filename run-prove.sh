#!/bin/sh
# SPARK check and proof run over the core (docs/SPARK.md). Needs gnatprove
# on PATH; never downloads a toolchain. Writes obj/spark/gnatprove/gnatprove.out.
set -e
cd "$(dirname "$0")"
gnatprove -P snake_spark.gpr --mode=all --level=2 --timeout=10 \
  --report=all -j0 "$@"
