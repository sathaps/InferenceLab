#!/usr/bin/env bash
# Pack the results of all experiments into one file in the home folder, for download.
cd "$(dirname "$0")"
out="$HOME/inferencelab_results_$(date +%Y%m%d_%H%M).tar.gz"
tar czf "$out" env.txt session.log hosted.log */results */logs */*.csv 07-quantization/quality 2> /dev/null
ls -lh "$out"
